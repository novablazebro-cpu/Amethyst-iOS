#import <Foundation/Foundation.h>
#import "SurfaceViewController.h"

#include <dlfcn.h>
#include "environ.h"
#include "utils.h"

#include "bridge_tbl.h"
#include "osm_bridge.h"
#include "osmesa_internal.h"

static osmesa_library handle;

void dlsym_OSMesa() {
    void* dl_handle = dlopen([NSString stringWithFormat:@"@rpath/%s", getenv("RENDERER")].UTF8String, RTLD_GLOBAL);
    NSCAssert(dl_handle, @(dlerror()));
    handle.OSMesaMakeCurrent = dlsym(dl_handle,"OSMesaMakeCurrent");
    handle.OSMesaGetCurrentContext = dlsym(dl_handle,"OSMesaGetCurrentContext");
    handle.OSMesaCreateContext = dlsym(dl_handle, "OSMesaCreateContext");
    handle.OSMesaDestroyContext = dlsym(dl_handle, "OSMesaDestroyContext");
    handle.OSMesaPixelStore = dlsym(dl_handle,"OSMesaPixelStore");
    handle.glGetString = dlsym(dl_handle,"glGetString");
    handle.glClearColor = dlsym(dl_handle, "glClearColor");
    handle.glClear = dlsym(dl_handle,"glClear");
    handle.glFinish = dlsym(dl_handle,"glFinish");
}

bool osm_init() {
    dlsym_OSMesa();
    return true; // no more specific initialization required
}

osm_render_window_t* osm_init_context(osm_render_window_t* share) {
    osm_render_window_t* render_window = calloc(1, sizeof(osm_render_window_t));
    OSMesaContext context = handle.OSMesaCreateContext(GL_RGBA, share ? share->context : NULL);
    if(!context) {
        NSLog(@"OSMBridge: FAILED to create context");
        free(render_window);
        return NULL;
    }
    render_window->context = context;
    return render_window;
}

void osm_apply_current_ll() {
    if (currentBundle->osm.width == windowWidth && currentBundle->osm.height == windowHeight) {
        return;
    }

    currentBundle->osm.width = windowWidth;
    currentBundle->osm.height = windowHeight;
    CFMutableDataRef oldBuffer = currentBundle->osm.buffer;
    CFIndex size = (CFIndex)currentBundle->osm.width * currentBundle->osm.height * 4;
    currentBundle->osm.buffer = CFDataCreateMutable(NULL, size);
    CFDataSetLength(currentBundle->osm.buffer, size);

    handle.OSMesaMakeCurrent(currentBundle->osm.context, CFDataGetMutableBytePtr(currentBundle->osm.buffer), GL_UNSIGNED_BYTE, currentBundle->osm.width, currentBundle->osm.height);
    if (oldBuffer) CFRelease(oldBuffer);
    handle.OSMesaPixelStore(OSMESA_ROW_LENGTH, currentBundle->osm.width);
    handle.OSMesaPixelStore(OSMESA_Y_UP, 0);
}

void osm_make_current(osm_render_window_t* bundle) {
    if(!bundle) {
        if (!currentBundle) return;
        if (currentBundle->osm.buffer) CFRelease(currentBundle->osm.buffer);
        CGColorSpaceRelease(currentBundle->osm.color_space);
        currentBundle->osm.buffer = NULL;
        currentBundle->osm.color_space = NULL;
        currentBundle->osm.width = currentBundle->osm.height = 0;
        currentBundle = NULL;
        //technically this does nothing as its not possible to unbind a context in OSMesa
        handle.OSMesaMakeCurrent(NULL, NULL, 0, 0, 0);
        return;
    }

    currentBundle = (basic_render_window_t *)bundle;
    if (!currentBundle->osm.color_space) {
        currentBundle->osm.color_space = CGColorSpaceCreateDeviceRGB();
    }
    osm_apply_current_ll();
}

static void releaseBuffer(void *buffer, const void *data, size_t size) {
    CFRelease(buffer);
}

void osm_swap_buffers() {
    if (!currentBundle) return;
    osm_apply_current_ll();
    handle.glFinish(); // this will force osmesa to write the last rendered image into the buffer
    osm_render_window_t bundle = currentBundle->osm;
    // The window can be resized before the main thread gets to this, so keep the
    // buffer and use the size it was drawn with
    CFRetain(bundle.buffer);
    CGColorSpaceRetain(bundle.color_space);
    dispatch_async(dispatch_get_main_queue(), ^{
    CGDataProviderRef bitmapProvider = CGDataProviderCreateWithData(bundle.buffer, CFDataGetBytePtr(bundle.buffer), (size_t)bundle.width * bundle.height * 4, releaseBuffer);
    CGImageRef bitmap = CGImageCreate(bundle.width, bundle.height, 8, 32, 4 * (size_t)bundle.width, bundle.color_space, kCGImageAlphaNoneSkipLast | kCGBitmapByteOrderDefault, bitmapProvider, NULL, FALSE, kCGRenderingIntentDefault);
    SurfaceViewController.surface.layer.contents = (__bridge id)bitmap;
    CGImageRelease(bitmap);
    CGDataProviderRelease(bitmapProvider);
    CGColorSpaceRelease(bundle.color_space);
    });
}

void osm_swap_interval(int swapInterval) {
    // Nothing to do here
}

void osm_terminate() {
    // Nothing to do here
}

void set_osm_bridge_tbl() {
    br_init = osm_init;
    br_init_context = (br_init_context_t) osm_init_context;
    br_make_current = (br_make_current_t) osm_make_current;
    br_swap_buffers = osm_swap_buffers;
    br_swap_interval = osm_swap_interval;
    br_terminate = osm_terminate;
}
