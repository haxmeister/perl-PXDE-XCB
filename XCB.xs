#include "EXTERN.h"
#include "perl.h"
#include "XSUB.h"
#include <xcb/xcb.h>
#include <xcb/xcbext.h>
#include <unistd.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>

typedef struct {
    xcb_connection_t *conn;
    pid_t pid;
    int fd;
    int screen;
#ifdef MULTIPLICITY
    PerlInterpreter *interp;
#endif
} px_conn;

/* Native state lives in extension magic, never in a Perl-visible integer. */
static int px_free(pTHX_ SV *sv, MAGIC *mg) {
    px_conn *p = (px_conn *)mg->mg_ptr;
    PERL_UNUSED_ARG(sv);
    if (p) {
        if (p->conn) {
            if (p->pid == getpid()) xcb_disconnect(p->conn);
            else if (p->fd >= 0) close(p->fd);
            /* A fork child must not enter inherited libxcb mutexes. Its copy
               of the libxcb heap is deliberately left to process teardown. */
        }
        Safefree(p);
        mg->mg_ptr = NULL;
    }
    return 0;
}
#ifdef USE_ITHREADS
static int px_dup(pTHX_ MAGIC *mg, CLONE_PARAMS *param) {
    PERL_UNUSED_ARG(param);
    mg->mg_ptr = NULL;
    return 0;
}
#endif
static MGVTBL px_vtbl = {
    0, 0, 0, 0, px_free, 0,
#ifdef USE_ITHREADS
    px_dup,
#else
    0,
#endif
    0
};
static px_conn *px_get(pTHX_ SV *self, int closed_ok) {
    MAGIC *mg;
    px_conn *p;
    if (!SvROK(self) || !(mg = mg_findext(SvRV(self), PERL_MAGIC_ext, &px_vtbl))
        || !(p = (px_conn *)mg->mg_ptr))
        croak("Not a PXDE::XCB connection (connections cannot cross ithreads)");
    if (p->pid != getpid()) croak("Cannot use an inherited XCB connection after fork; open a new connection");
#ifdef MULTIPLICITY
    if (p->interp != aTHX) croak("Cannot share XCB connections between Perl interpreters");
#endif
    if (!closed_ok && !p->conn) croak("XCB connection is closed");
    return p;
}
static void px_put(pTHX_ HV *h, const char *key, UV value) {
    hv_store(h, key, (I32)strlen(key), newSVuv(value), 0);
}
static xcb_screen_t *px_screen(pTHX_ px_conn *p) {
    xcb_screen_iterator_t it;
    int n = p->screen;
    const xcb_setup_t *setup = xcb_get_setup(p->conn);
    if (!setup || xcb_connection_has_error(p->conn)) croak("XCB connection has failed");
    it = xcb_setup_roots_iterator(setup);
    while (n-- && it.rem) xcb_screen_next(&it);
    if (!it.rem) croak("Selected X11 screen does not exist");
    return it.data;
}

MODULE = PXDE::XCB PACKAGE = PXDE::XCB
PROTOTYPES: DISABLE

SV *
_connect(class, display)
    SV *class
    SV *display
  PREINIT:
    px_conn *p;
    SV *inner;
    SV *obj;
    MAGIC *mg;
    const char *name = NULL;
    STRLEN len;
    int error;
  CODE:
    if (SvROK(class) || !SvOK(class)) croak("Class must be a string");
    if (SvOK(display)) {
        if (SvROK(display)) croak("Display must be a string or undef");
        name = SvPVbyte(display, len);
        if (strlen(name) != len) croak("Display must not contain NUL bytes");
    }
    inner = sv_2mortal(newSV(0));
    obj = sv_2mortal(newRV_inc(inner));
    sv_bless(obj, gv_stashsv(class, GV_ADD));
    mg = sv_magicext(inner, NULL, PERL_MAGIC_ext, &px_vtbl, NULL, 0);
    Newxz(p, 1, px_conn);
    mg->mg_ptr = (char *)p;
#ifdef USE_ITHREADS
    mg->mg_flags |= MGf_DUP;
#endif
    p->pid = getpid();
    p->fd = -1;
#ifdef MULTIPLICITY
    p->interp = aTHX;
#endif
    p->conn = xcb_connect(name, &p->screen);
    error = p->conn ? xcb_connection_has_error(p->conn) : XCB_CONN_ERROR;
    if (error) {
        if (p->conn) xcb_disconnect(p->conn);
        p->conn = NULL;
        croak("Cannot connect to X11 display (XCB connection error %d)", error);
    }
    p->fd = xcb_get_file_descriptor(p->conn);
    (void)px_screen(aTHX_ p);
    RETVAL = newSVsv(obj);
  OUTPUT: RETVAL

void
close(self)
    SV *self
  PREINIT:
    px_conn *p;
  CODE:
    p = px_get(aTHX_ self, 1);
    if (p->conn) {
        xcb_disconnect(p->conn);
        p->conn = NULL;
        p->fd = -1;
    }

int
has_error(self)
    SV *self
  CODE:
    RETVAL = xcb_connection_has_error(px_get(aTHX_ self, 0)->conn);
  OUTPUT: RETVAL

int
file_descriptor(self)
    SV *self
  CODE:
    RETVAL = px_get(aTHX_ self, 0)->fd;
  OUTPUT: RETVAL

int
flush(self)
    SV *self
  CODE:
    RETVAL = xcb_flush(px_get(aTHX_ self, 0)->conn);
  OUTPUT: RETVAL

SV *
screen(self)
    SV *self
  PREINIT:
    px_conn *p;
    xcb_screen_t *s;
    HV *h;
  CODE:
    p = px_get(aTHX_ self, 0);
    s = px_screen(aTHX_ p);
    h = (HV *)sv_2mortal((SV *)newHV());
    px_put(aTHX_ h, "number", p->screen);
    px_put(aTHX_ h, "root", s->root);
    px_put(aTHX_ h, "width_in_pixels", s->width_in_pixels);
    px_put(aTHX_ h, "height_in_pixels", s->height_in_pixels);
    px_put(aTHX_ h, "width_in_millimeters", s->width_in_millimeters);
    px_put(aTHX_ h, "height_in_millimeters", s->height_in_millimeters);
    px_put(aTHX_ h, "root_depth", s->root_depth);
    px_put(aTHX_ h, "root_visual", s->root_visual);
    px_put(aTHX_ h, "black_pixel", s->black_pixel);
    px_put(aTHX_ h, "white_pixel", s->white_pixel);
    RETVAL = newRV_inc((SV *)h);
  OUTPUT: RETVAL
