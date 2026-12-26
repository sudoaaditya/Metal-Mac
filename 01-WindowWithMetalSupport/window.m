#import <Foundation/Foundation.h>
#include <stdio.h>
#include <Metal/Metal.h>
#import <Cocoa/Cocoa.h>
#import <MetalKit/MetalKit.h>

// Macros
#define WIN_WIDTH 800
#define WIN_HEIGHT 600

char gszLogFileName[] = "_MetalWindowLog.txt";
FILE *fptr = NULL;

// Forward Interface Declaration
@interface AppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate>
@end

@interface MyMTKView: MTKView <MTKViewDelegate>
@end

// Main
int main(int argc, char *argv[])
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    NSApp = [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    
    [NSApp setDelegate: [[AppDelegate alloc] init]];

    [NSApp run];

    [pool release];
    
    return 0;
}

// AppDelegate Implementation
@implementation AppDelegate {
    @private 
        NSWindow *window;
        MyMTKView *view;
}


- (void)applicationDidFinishLaunching:(NSNotification *)notification {

    // Code
    //Log File!.
    NSBundle *appBundle = [NSBundle mainBundle];
    NSString *appDirName = [appBundle bundlePath];
    NSString *parentDirPath = [appDirName stringByDeletingLastPathComponent];
    NSString *logFileNameWithPath = [NSString stringWithFormat:@"%@/%s", parentDirPath, gszLogFileName];
    const char* szLogFileName = [logFileNameWithPath cStringUsingEncoding:NSASCIIStringEncoding];
    
    fptr = fopen(szLogFileName, "w");
    if(fptr == NULL) {
        printf("Cannot Create Log File!...");
        [self release];
        [NSApp terminate:self];
    }
    else {
        fprintf(fptr, "Log File Created Successfully!!\n\n");
    }

    //Create Window!.
    NSRect winRect = NSMakeRect(0.0, 0.0, WIN_WIDTH, WIN_HEIGHT);
    
    window = [[NSWindow alloc]initWithContentRect:winRect styleMask: NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable backing: NSBackingStoreBuffered defer:NO];
    
    [window setTitle:@"macOS:: Metal Window!."];
    [window center];
    [window setBackgroundColor: [NSColor blackColor]];

    // To support fullscreen of primary monitor among multi-monitor displays.
    [window setCollectionBehavior:NSWindowCollectionBehaviorFullScreenPrimary];

    //Create View
    view = [[MyMTKView alloc] initWithFrame: winRect];
    [window setContentView: view];
    //Set Delegate
    [window setDelegate: self];
    [window makeKeyAndOrderFront: self];

    // Tell NS app to active this window ignoring other apps.
    [NSApp activateIgnoringOtherApps: YES];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    // Code
    [self release];
    fprintf(fptr, "\nLog File Closed Successfully!!");
    fclose(fptr);
}

- (void) windowWillClose:(NSNotification *)notification {
    // Code
    [NSApp terminate: self];
}

- (void) dealloc {
    // Code
    [view release];
    [window release];
    [super dealloc];
}
@end


// MyMTKView Implementation
@implementation MyMTKView {
    @private
        id<MTLDevice> metalDevice;
        id<MTLCommandQueue> metalCommandQueue;

        MTLViewport metalViewport;
        MTLClearColor metalClearColor;
}

- (id) initWithFrame:(NSRect) rect {
    // Code
    self = [super initWithFrame:rect];

    if(self) {
        [[self window] setContentView:self];
        // set auto-resizing
        [self setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
        [self setDelegate:self];

        // initialize metal
        [self initMetal];
    }

    return self;
}

- (void) initMetal {
    // Code
    // Print Metal Device Info
    [self printMetalInfo];

    // Create System Default Metal Device
    metalDevice = MTLCreateSystemDefaultDevice();
    // Set Metal Device to MTKView
    [self setDevice:metalDevice];

    // Create Device's Command Queue
    metalCommandQueue = [metalDevice newCommandQueue];

    // Set Color Pixel Format of MTKView
    [self setColorPixelFormat:MTLPixelFormatBGRA8Unorm_sRGB];

    // Set Clear Color
    metalClearColor = MTLClearColorMake(0.0, 0.0, 1.0, 1.0);

    // resize warmup call
    [self mtkView:self drawableSizeWillChange:[self drawableSize]];
}

- (void) printMetalInfo {
    // Code
    int nDevices = -1;

    fprintf(fptr, "Metal Device Info\n");

    //iterate through all available Metal devices to get their info
    // get number of all metal capable devices
    NSArray<id<MTLDevice>> *devices = MTLCopyAllDevices();
    nDevices = (int)[devices count];

    fprintf(fptr, "Metal Device Count: %d\n", nDevices);

    for(int i = 0; i < nDevices; i++) {
        id<MTLDevice> device = devices[i];
        fprintf(fptr, "Device %d: %s\n", i, [[device name] UTF8String]);

        if(device.isLowPower == YES) {
            fprintf(fptr, "Device %d is Low Power Device\n", i);
        } else {
            fprintf(fptr, "Device %d is not Low Power Device\n", i);
        }

        if(device.isHeadless == YES) {
            fprintf(fptr, "Device %d is Headless Device\n", i);
        } else {
            fprintf(fptr, "Device %d is not Headless Device\n", i);
        }

        // highest feature set supported by this device
        if([device supportsFamily:MTLGPUFamilyApple7] == YES) {
            fprintf(fptr, "Device %d supports MTLGPUFamilyApple7 [MTLGPUFamilyMac2] \n", i);
        }
    }
}

// overridden implementation of resizing of MTKView
- (void) mtkView:(nonnull MTKView *)view drawableSizeWillChange:(CGSize)size {
    // Code
    CGFloat width = size.width;
    CGFloat height = size.height;

    if(height <= 0.0) {
        height = 1.0;
    }

    // Initialize Metal Viewport
    metalViewport.originX = 0.0;
    metalViewport.originY = 0.0;
    metalViewport.width = width;
    metalViewport.height = height;
    metalViewport.znear = 0.0;
    metalViewport.zfar = 1.0;
}

// overridden implementation of MTKView's draw method
- (void) drawInMTKView:(nonnull MTKView *)view {
    // Code

    // Get Current Drawable
    id<CAMetalDrawable> drawable = [self currentDrawable];

    // Get Render Pass Descriptor
    MTLRenderPassDescriptor *metalRenderPassDescriptor = [self currentRenderPassDescriptor];

    if(drawable == nil || metalRenderPassDescriptor == nil) {
        return;
    }

    // Set render pass descriptor's color attachment as a. color & b. texture
    metalRenderPassDescriptor.colorAttachments[0].clearColor = metalClearColor;
    metalRenderPassDescriptor.colorAttachments[0].texture = drawable.texture;

    // Create a Metal Command Buffer to hold metal rendering commands
    id<MTLCommandBuffer> metalCommandBuffer = [metalCommandQueue commandBuffer];

    // Create a Metal Render Command Encoder from above command buffer
    id<MTLRenderCommandEncoder> metalRenderCommandEncoder = [metalCommandBuffer renderCommandEncoderWithDescriptor:metalRenderPassDescriptor];

    // Set Metal Viewport
    [metalRenderCommandEncoder setViewport:metalViewport];

    // Here there should be our drawing

    // End Encoding
    [metalRenderCommandEncoder endEncoding];

    // present drawable to metal command buffer and commit the command buffer to GPU
    [metalCommandBuffer presentDrawable:drawable];
    [metalCommandBuffer commit];
}

// To Make View As First Responder.
- (BOOL) acceptsFirstResponder {
    // Code
    [[self window] makeFirstResponder: self];
    return(YES);
}

- (void) keyDown:(NSEvent *) event {
    // Code
    //This to Take first key pressed in the multiple keyDowns
    int keyCode = (int)[[event characters] characterAtIndex:0];
    
    switch (keyCode) {
        case 27: //Esc
            // Terminate App.
            [NSApp terminate: self];
            break;
            
        case 'F':
        case 'f':
            [[self window] toggleFullScreen:self];
            break;
            
        default:
            break;
    }
    
}

- (void) dealloc {
    // Code
    if(metalCommandQueue) {
        [metalCommandQueue release];
        metalCommandQueue = nil;
    }
    if(metalDevice) {
        [metalDevice release];
        metalDevice = nil;
    }

    [super dealloc];
}

@end