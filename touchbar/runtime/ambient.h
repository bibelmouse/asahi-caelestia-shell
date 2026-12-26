#pragma once
#include <QtQuick/QQuickPaintedItem>
#include <QtGui/QPainter>
#include <cmath>
#include <vector>

// CPU-only renderer shared by the ARM session, editor and Qt Quick tests.
// Accumulate coverage only near the lit pixels. No full-panel blur passes.
class AmbientInk : public QQuickPaintedItem {
    Q_OBJECT
    int effect=0;
    double phase=0, strength=0, glow=0, gain=1, speed=1;
    QColor accent;
    QVariantList values;
    static double sat(double v){return qBound(0.,v,1.);}
    static QRgb blend(QRgb a, QRgb b, double f){
        return qRgb(qRound(qRed(a)+(qRed(b)-qRed(a))*f),
                    qRound(qGreen(a)+(qGreen(b)-qGreen(a))*f),
                    qRound(qBlue(a)+(qBlue(b)-qBlue(a))*f));
    }
public:
    Q_INVOKABLE void frame(int fx,double t,QColor color,double intensity,double halo,
                           double sensitivity,double rate,QVariantList samples){
        effect=fx;phase=t;accent=color;strength=sat(intensity);glow=sat(halo);
        gain=sensitivity;speed=rate;values=std::move(samples);update();
    }
    void paint(QPainter *p) override {
        const int w=qRound(width()),h=qRound(height());
        const bool wave=effect==1, music=wave||effect==2;
        if(w<=0||h<=0||strength<=0||!accent.isValid()||
           (music && values.size()!=(wave?200:32)))return;
        QImage image(w,h,QImage::Format_ARGB32_Premultiplied);
        image.fill(Qt::transparent);
        const double mid=h*.5, pivot=.5+.32*std::sin(phase*.6);
        const QRgb first=accent.darker(240).rgb(), center=accent.rgb();
        const QRgb last=QColor::fromHslF(std::fmod(qMax(0.f,accent.hslHueF())+.17,1.),.74,.58).rgb();
        auto ink=[&](int x){
            double f=(x+.5)/w;
            return f<pivot?blend(first,center,f/pivot):blend(center,last,(f-pivot)/(1-pivot));
        };
        QRgb *const pixels=reinterpret_cast<QRgb*>(image.bits());
        const int stride=image.bytesPerLine()/sizeof(QRgb);
        auto dot=[&](int x,int y,QRgb rgb,double alpha){
            auto &dst=pixels[y*stride+x];
            const int a=qRound(sat(alpha)*strength*255);
            if(a>qAlpha(dst))dst=qPremultiply(qRgba(qRed(rgb),qGreen(rgb),qBlue(rgb),a));
        };
        if(music){
            const int pad=w>900?24:9, count=qMax(2,int((w-2*pad)/6.375));
            const double pitch=double(w-2*pad)/count;
            const int n=values.size();
            const int span=wave?qBound(30,qRound(count*.64/qMax(.25,speed)),n):n;
            auto at=[&](int i){return values[qBound(0,i,n-1)].toDouble();};
            auto smooth=[&](int i){return (at(i-1)+4*at(i)+at(i+1))/6;};
            for(int i=0;i<count;i++){
                const double pos=n-span+double(i)*(span-1)/(count-1);
                const int idx=int(pos);
                const double t=pos-idx, a=smooth(idx);
                const double power=a+(smooth(idx+1)-a)*t*t*(3-2*t);
                const double taper=sat((qMin(i,count-1-i)+.3)/3);
                const double half=.75+sat(power*gain*1.16)*h*(wave?.33:.38)*taper;
                const double cx=pad+(i+.5)*pitch;
                for(int x=qMax(0,int(cx)-4);x<qMin(w,int(cx)+5);x++){
                    const double dx=x+.5-cx;
                    const auto rgb=ink(x);
                    for(int y=qMax(0,int(mid-half)-5);y<qMin(h,int(mid+half)+6);y++){
                        const double dy=qMax(0.,std::abs(y+.5-mid)-half);
                        const double d=std::sqrt(dx*dx+dy*dy);
                        dot(x,y,rgb,qMax(2.25-d,glow*.21*sat(1.-d/4.5)));
                    }
                }
            }
        }else if(effect==4){
            for(int x=0;x<w;x++){
                const auto rgb=ink(x);
                const double height=h*.31*std::cos(phase*.32+x*.003);
                for(int i=0;i<4;i++){
                    const double cy=mid+height*std::sin(x*.009+phase+i*.5);
                    for(int y=qMax(0,int(cy)-6);y<qMin(h,int(cy)+7);y++){
                        const double d=std::abs(y+.5-cy);
                        dot(x,y,rgb,qMax(1.5+i*.275-d,glow*.3*sat(1.-d/6)));
                    }
                }
            }
        }else if(effect==0){
            std::vector<QRgb> ramp(w);
            for(int x=0;x<w;x++)ramp[x]=ink(x);
            for(int y=0;y<h;y++){
                const double d=y+.5-mid;
                const double alpha=std::exp(-d*d/(130+110*glow));
                for(int x=0;x<w;x++)dot(x,y,ramp[x],alpha);
            }
        }
        p->drawImage(0,0,image);
    }
};
