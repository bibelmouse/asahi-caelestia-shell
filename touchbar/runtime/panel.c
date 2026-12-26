#define _GNU_SOURCE
#include <sys/socket.h>
int session_peer(int fd){
    struct ucred peer;
    socklen_t len=sizeof peer;
    return !getsockopt(fd,SOL_SOCKET,SO_PEERCRED,&peer,&len) && peer.uid==DESKTOP_UID;
}
// Narrow libdrm / evdev ABI. Caller owns the file descriptors until exit.
#include <xf86drm.h>
#include <xf86drmMode.h>
#include <drm_fourcc.h>
#include <sys/mman.h>
#include <linux/input.h>
#include <unistd.h>
#include <poll.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <errno.h>

static int card;
static uint32_t fb, crtc, connector;
static drmModeModeInfo active_mode;
static int blanked;
int panel_power(int on) {
    if (!on && !blanked) {
        if(drmModeSetCrtc(card,crtc,0,0,0,NULL,0,NULL)) {
            fprintf(stderr,"ADP blank unavailable, OLED luminance is zero\n");
            return 0;
        }
        blanked=1;
    } else if (on && (blanked || on==2)) {
        if(drmModeSetCrtc(card,crtc,fb,0,0,&connector,1,&active_mode))return -1;
        blanked=0;
    }
    return 0;
}
static uint32_t *pixels;
static unsigned pitch;

int panel_init(int fd, int input, int *axes) {
    struct input_absinfo a;
    if (ioctl(input, EVIOCGABS(ABS_MT_SLOT), &a) || a.minimum || a.maximum < 0 || a.maximum > 255) return -1;
    axes[4] = a.maximum+1;
    for (int i=0;i<2;i++) {
        if (ioctl(input,EVIOCGABS(ABS_MT_POSITION_X+i),&a) || a.maximum<=a.minimum) return -1;
        axes[i*2]=a.minimum; axes[i*2+1]=a.maximum;
    }
    if (ioctl(input,EVIOCGRAB,1) || !drmIsMaster(fd)) return -1;
    drmModeRes *res=drmModeGetResources(fd);
    if (!res || res->count_connectors!=1 || res->count_crtcs!=1) return -1;
    drmModeConnector *c=drmModeGetConnector(fd,res->connectors[0]);
    if (!c || c->connector_type!=DRM_MODE_CONNECTOR_DSI || c->connection!=DRM_MODE_CONNECTED) return -1;
    int i=0;
    while (i<c->count_modes && (c->modes[i].hdisplay!=60 || c->modes[i].vdisplay!=2008)) i++;
    if (i==c->count_modes) return -1;
    uint32_t handle;
    uint64_t size, offset;
    if (drmModeCreateDumbBuffer(fd,64,2008,32,0,&handle,&pitch,&size) ||
        pitch<256 || pitch%4 || size<2008ull*pitch ||
        drmModeMapDumbBuffer(fd,handle,&offset)) return -1;
    pixels=mmap(NULL,size,PROT_READ|PROT_WRITE,MAP_SHARED,fd,offset);
    if (pixels==MAP_FAILED) return -1;
    memset(pixels,0,size);
    uint32_t handles[4]={handle}, strides[4]={pitch}, offsets[4]={0};
    if (drmModeAddFB2(fd,64,2008,DRM_FORMAT_XRGB8888,handles,strides,offsets,&fb,0) ||
        drmModeSetCrtc(fd,res->crtcs[0],fb,0,0,&c->connector_id,1,&c->modes[i])) return -1;
    fprintf(stderr,"ADP XRGB8888 pitch %u mode %u Hz, %d slots\n",pitch,c->modes[i].vrefresh,axes[4]);
    connector=c->connector_id; crtc=res->crtcs[0]; active_mode=c->modes[i];
    drmModeFreeConnector(c); drmModeFreeResources(res);
    card=fd;
    return 0;
}
static void rotate_frame(const uint8_t *src) {
    for (unsigned x=0;x<2008;x++)
        for (unsigned y=0;y<60;y++)
            memcpy(pixels+x*(pitch/4)+59-y,src+4*(2008*y+x),4);
}
int panel_frame(const uint8_t *src) {
    rotate_frame(src);
    drmModeClip clip={0,0,60,2008};
    return blanked ? 0 : drmModeDirtyFB(card,fb,&clip,1);
}
int panel_wait(int sock,int touch,int keyboard,int lid,int *ev,int timeout) {
    struct pollfd fds[]={{sock,POLLIN,0},{touch,POLLIN,0},{keyboard,POLLIN,0},{lid,POLLIN,0}};
    int n=poll(fds,4,timeout);
    if(n<=0) return n ? -1 : 0;
    for(int i=3;i>=0;i--){
        if(fds[i].revents&(POLLERR|POLLNVAL|POLLHUP)) return -1;
        if(!(fds[i].revents&POLLIN)) continue;
        if(!i) return 1;
        struct input_event e;
        if(read(fds[i].fd,&e,sizeof e)!=sizeof e) return -1;
        if(e.type==EV_SYN && e.code==SYN_DROPPED) return -1;
        // Never forward keyboard characters. Only Fn and a generic activity signal.
        if(i==2) return e.type==EV_KEY ? (e.code==KEY_FN ? 4+!!e.value : 3) : 0;
        if(i==3) return e.type==EV_SW && e.code==SW_LID ? 6+!!e.value : 0;
        ev[0]=e.type; ev[1]=e.code; ev[2]=e.value; return 2;
    }
    return 0;
}
int lid_closed(int fd){
    unsigned long flags=0;
    return ioctl(fd, EVIOCGSW(sizeof(flags)), &flags)<0 ? -1 : !!(flags & (1UL<<SW_LID));
}
