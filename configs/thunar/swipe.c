/* Per-window horizontal touchpad history, loaded by Thunar only. */
#include <gtk/gtk.h>
#include <math.h>

typedef struct {
    guint32 last;
    double x, y;
    gboolean done;
} Stroke;

static int step(Stroke *s, guint32 time, double dx, double dy, gboolean end) {
    if (end || time - s->last > 220)
        *s = (Stroke){0};
    s->last = time;
    if (s->done || end)
        return 0;
    s->x += dx;
    s->y += fabs(dy);
    if (s->y >= 1.5 && s->y > fabs(s->x))
        s->done = TRUE;  /* don't turn a vertical scroll into navigation */
    if (!s->done && fabs(s->x) >= 3 && fabs(s->x) > 1.6 * s->y) {
        s->done = TRUE;
        return s->x < 0 ? -1 : 1;
    }
    return 0;
}

static gboolean move(gpointer data) {
    GtkWidget *view = data;
    GtkWidget *win = gtk_widget_get_toplevel(view);
    if (gtk_widget_get_mapped(view) && GTK_IS_WINDOW(win) && gtk_window_is_active(GTK_WINDOW(win))) {
        int dir = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(view), "caelestia-nav"));
        gtk_accel_groups_activate(G_OBJECT(win), dir < 0 ? GDK_KEY_Left : GDK_KEY_Right, GDK_MOD1_MASK);
    }
    return G_SOURCE_REMOVE;
}

static gboolean scroll(GSignalInvocationHint *hint, guint n, const GValue *args, gpointer data) {
    GtkWidget *widget = g_value_get_object(args);
    GdkEventScroll *e = g_value_get_boxed(args + 1);
    GType type = g_type_from_name("ThunarStandardView");
    if (!type || e->direction != GDK_SCROLL_SMOOTH)
        return TRUE;
    GtkWidget *view = gtk_widget_get_ancestor(widget, type);
    /* Observe one delivery per event in the icon/list view. Never navigate
       over the sidebar, path entry, tab bar or a horizontally scrollable list. */
    if (!view || gtk_widget_get_parent(widget) != view || !GTK_IS_SCROLLED_WINDOW(view))
        return TRUE;
    if (!g_str_equal(G_OBJECT_TYPE_NAME(gtk_widget_get_toplevel(view)), "ThunarWindow"))
        return TRUE;
    GtkAdjustment *h = gtk_scrolled_window_get_hadjustment(GTK_SCROLLED_WINDOW(view));
    if (gtk_adjustment_get_upper(h) - gtk_adjustment_get_lower(h) > gtk_adjustment_get_page_size(h) + 1)
        return TRUE;
    Stroke *s = g_object_get_data(G_OBJECT(view), "caelestia-stroke");
    if (!s) {
        s = g_new0(Stroke, 1);
        g_object_set_data_full(G_OBJECT(view), "caelestia-stroke", s, g_free);
    }
    if (e->state & (GDK_SHIFT_MASK | GDK_CONTROL_MASK | GDK_MOD1_MASK | GDK_BUTTON1_MASK | GDK_SUPER_MASK)) {
        *s = (Stroke){.last=e->time, .done=TRUE};
        return TRUE;
    }
    int dir = step(s, e->time, e->delta_x, e->delta_y, e->is_stop);
    if (dir) {
        g_object_set_data(G_OBJECT(view), "caelestia-nav", GINT_TO_POINTER(dir));
        g_idle_add_full(G_PRIORITY_DEFAULT_IDLE, move, g_object_ref(view), g_object_unref);
    }
    return TRUE;
}

static gboolean install_hook(gpointer unused) {
    gpointer klass = g_type_class_ref(GTK_TYPE_WIDGET);
    g_signal_add_emission_hook(g_signal_lookup("scroll-event", GTK_TYPE_WIDGET), 0, scroll, NULL, NULL);
    g_type_class_unref(klass);
    return G_SOURCE_REMOVE;
}

G_MODULE_EXPORT void gtk_module_init(gint *argc, gchar ***argv) {
    g_idle_add(install_hook, NULL);
}
