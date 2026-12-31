#import <Foundation/Foundation.h>
#include <stdio.h>
#include <Metal/Metal.h>
#import <Cocoa/Cocoa.h>
#import <MetalKit/MetalKit.h>

#import "../../mathlib/MathLibrary.h"

// Macros
#define WIN_WIDTH 800
#define WIN_HEIGHT 600

// create structure for uniforms to match with shader's uniform structure
typedef struct {
    matrix_float4x4 modelViewProjectionMatrix;
} mvpUniforms;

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
        [NSApp terminate:self];
        return;
    }
    else {
        fprintf(fptr, "Log File Created Successfully!!\n\n");
    }

    //Create Window!.
    NSRect winRect = NSMakeRect(0.0, 0.0, WIN_WIDTH, WIN_HEIGHT);
    
    window = [[NSWindow alloc]initWithContentRect:winRect styleMask: NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable backing: NSBackingStoreBuffered defer:NO];

    [window setTitle:@"macOS:: Metal - Colored Rectangle"];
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
    if(fptr) {
        fprintf(fptr, "\nLog File Closed Successfully!!");
        fclose(fptr);
        fptr = NULL;
    }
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

        id<MTLLibrary> metalLibrary;
        id<MTLRenderPipelineState> metalRenderPipelineState;
        matrix_float4x4 perspectiveProjectionMatrix;

        id<MTLBuffer> metalBufferPosition;
        id<MTLBuffer> metalBufferColor;
        id<MTLBuffer> mvpUniform;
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

    // Shader in MSL - Metal Shading Language - this lang is cpp based and is similar to HLSL and GLSL
    NSString *metalShaderSourceCode =
        @"#include <metal_stdlib>\n"
        "using namespace metal;\n"
        "struct Uniform {\n"
        "    float4x4 modelViewProjectionMatrix;\n"
        "};\n"
        "struct VertexOut {\n"
        "    float4 position [[ position ]];\n"
        "    float4 color;\n"
        "};\n"
        "vertex VertexOut vertex_main(const device packed_float3 *vertices [[ buffer(0) ]],\n"
        "                           const device packed_float3 *colors [[ buffer(1) ]],\n"
        "                           constant Uniform *uniforms [[ buffer(2) ]],\n"
        "                           uint vertexId [[ vertex_id ]]) {\n"
        "    VertexOut out;\n"
        "    out.position = uniforms->modelViewProjectionMatrix * float4(float3(vertices[vertexId]), 1.0);\n"
        "    out.color = float4(colors[vertexId], 1.0);\n"
        "    return out;\n"
        "}\n"
        "fragment float4 fragment_main(VertexOut in [[ stage_in ]]) {\n"
        "    return in.color;\n"
        "}\n";

    // create shader library from source code
    NSError *err = nil;
    metalLibrary = [metalDevice newLibraryWithSource:metalShaderSourceCode options:nil error:&err];
    if(metalLibrary == nil) {
        fprintf(fptr, "Error in creating Metal Library: %s\n", [[err localizedDescription] UTF8String]);
        return;
    }

    // create vertex and fragment functions from library
    id<MTLFunction> metal_vertex_shader_function = [metalLibrary newFunctionWithName:@"vertex_main"];
    if(metal_vertex_shader_function == nil) {
        fprintf(fptr, "Error in creating Metal Vertex Shader Function\n");
        return;
    }
    id<MTLFunction> metal_fragment_shader_function = [metalLibrary newFunctionWithName:@"fragment_main"];
    if(metal_fragment_shader_function == nil) {
        fprintf(fptr, "Error in creating Metal Fragment Shader Function\n");
        [metal_vertex_shader_function release];
        return;
    }

    // create render pipeline state descriptor and set vertex and fragment functions
    MTLRenderPipelineDescriptor *metalRenderPipelineDescriptor = [[MTLRenderPipelineDescriptor alloc] init];
    metalRenderPipelineDescriptor.vertexFunction = metal_vertex_shader_function;
    metalRenderPipelineDescriptor.fragmentFunction = metal_fragment_shader_function;
    metalRenderPipelineDescriptor.colorAttachments[0].pixelFormat = self.colorPixelFormat;

    err = nil;

    // Create Render Pipeline State
    metalRenderPipelineState = [metalDevice newRenderPipelineStateWithDescriptor:metalRenderPipelineDescriptor error:&err];

    // descriptor and functions are no longer needed once the pipeline state is created
    [metalRenderPipelineDescriptor release];
    [metal_fragment_shader_function release];
    [metal_vertex_shader_function release];

    if(metalRenderPipelineState == nil) {
        fprintf(fptr, "Error in creating Metal Render Pipeline State: %s\n", [[err localizedDescription] UTF8String]);
        return;
    }

    // declare rectangle positions
    const float rectanglePositions[] = {
        // Triangle 1
        1.0f, 1.0f, 0.0f, // top right
        -1.0f, 1.0f, 0.0f, // left top
        1.0f, -1.0f, 0.0f, // bottom right

        // Triangle 2
        1.0f, -1.0f, 0.0f, // bottom right
        -1.0f, 1.0f, 0.0f, // top left
        -1.0, -1.0, 0.0f, //bottom left
    };

    const float rectangleColors[] = {
        0.0f, 0.0f, 1.0f, // blue
        0.0f, 0.0f, 1.0f, // blue
        0.0f, 0.0f, 1.0f, // blue

        0.0f, 0.0f, 1.0f, // blue
        0.0f, 0.0f, 1.0f, // blue
        0.0f, 0.0f, 1.0f, // blue
    };

    // create vertex buffer for rectangle positions
    metalBufferPosition = [metalDevice newBufferWithBytes:rectanglePositions length:sizeof(rectanglePositions) options:MTLResourceCPUCacheModeDefaultCache];
    if(metalBufferPosition == nil) {
        fprintf(fptr, "Error in creating Metal Buffer for Triangle Positions\n");
        return;
    }

    // create vertex buffer for rectangle colors
    metalBufferColor = [metalDevice newBufferWithBytes:rectangleColors length:sizeof(rectangleColors) options:MTLResourceCPUCacheModeDefaultCache];
    if(metalBufferColor == nil) {
        fprintf(fptr, "Error in creating Metal Buffer for Rectangle Colors\n");
        return;
    }

    mvpUniform = [metalDevice newBufferWithLength:sizeof(mvpUniforms) options:0];
    if(mvpUniform == nil) {
        fprintf(fptr, "Error in creating Metal Buffer for MVP Uniforms\n");
        return;
    }

    // Set Clear Color // black color
    metalClearColor = MTLClearColorMake(0.0, 0.0, 0.0, 1.0);

    perspectiveProjectionMatrix = identity();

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

    [devices release];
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

    // Update Perspective Projection Matrix
    perspectiveProjectionMatrix =  perspective_projection(45.0f, (float)metalViewport.width/(float)metalViewport.height, 0.1f, 100.0f);
}

// overridden implementation of MTKView's draw method
- (void) drawInMTKView:(nonnull MTKView *)view {
    // Code 

    matrix_float4x4 modelViewMatrix = identity();
    matrix_float4x4 modelViewProjectionMatrix = identity();
    
    // translation vector
    vector_float3 translation_vector = {0.0f, 0.0f, -3.0f};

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

    // Set Metal Render Pipeline State
    [metalRenderCommandEncoder setRenderPipelineState:metalRenderPipelineState];

    // set the rectangle winding order
    [metalRenderCommandEncoder setFrontFacingWinding:MTLWindingCounterClockwise];

    // transformations
    // translation
    modelViewMatrix = translation(translation_vector);
    modelViewProjectionMatrix = matrix_multiply(perspectiveProjectionMatrix, modelViewMatrix);

    // send model-view-projection matrix to vertex shader
    mvpUniforms *uniforms = (mvpUniforms *)[mvpUniform contents];
    uniforms->modelViewProjectionMatrix = modelViewProjectionMatrix;

    // set position vertex buffer & color vertex buffer
    [metalRenderCommandEncoder setVertexBuffer:metalBufferPosition offset:0 atIndex:0];
    [metalRenderCommandEncoder setVertexBuffer:metalBufferColor offset:0 atIndex:1];

    // set mvp uniform buffer
    [metalRenderCommandEncoder setVertexBuffer:mvpUniform offset:0 atIndex:2];

    // Here there should be our drawing
    [metalRenderCommandEncoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3 instanceCount:1];
    [metalRenderCommandEncoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:3 vertexCount:3 instanceCount:1];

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
    if(mvpUniform) {
        [mvpUniform release];
        mvpUniform = nil;
    }

    if(metalBufferColor) {
        [metalBufferColor release];
        metalBufferColor = nil;
    }

    if(metalBufferPosition) {
        [metalBufferPosition release];
        metalBufferPosition = nil;
    }

    if(metalRenderPipelineState) {
        [metalRenderPipelineState release];
        metalRenderPipelineState = nil;
    }

    if(metalLibrary) {
        [metalLibrary release];
        metalLibrary = nil;
    }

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