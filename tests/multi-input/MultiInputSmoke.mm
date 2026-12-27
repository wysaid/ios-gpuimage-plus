#import <UIKit/UIKit.h>
#import <OpenGLES/EAGL.h>
#import <cge/cge.h>

#include <array>
#include <cmath>
#include <cstdio>

using namespace CGE;
using Pixel = std::array<GLubyte, 4>;
static const char* shader =
    "precision mediump float; varying vec2 textureCoordinate;"
    "uniform sampler2D inputImageTexture; uniform sampler2D inputTexture0;"
    "uniform sampler2D inputTexture1;"
    "void main(){vec4 s=texture2D(inputImageTexture,textureCoordinate);"
    "vec4 a=texture2D(inputTexture0,textureCoordinate);"
    "vec4 b=texture2D(inputTexture1,textureCoordinate);"
    "gl_FragColor=vec4(s.r,a.g,b.b,b.a);}";

static GLuint texture(Pixel pixel)
{
    GLuint name = 0;
    glGenTextures(1, &name);
    glBindTexture(GL_TEXTURE_2D, name);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    std::array<Pixel, 4> pixels = {pixel, pixel, pixel, pixel};
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 2, 2, 0, GL_RGBA, GL_UNSIGNED_BYTE, pixels.data());
    return name;
}
static bool equal(Pixel actual, Pixel expected)
{
    for (size_t i = 0; i < actual.size(); ++i)
        if (std::abs(int(actual[i]) - int(expected[i])) > 2) return false;
    return true;
}
static bool render(CGEImageHandler& handler, Pixel expected)
{
    const Pixel source = {40, 80, 120, 255};
    std::array<Pixel, 4> pixels = {source, source, source, source};
    if (!handler.updateData(pixels.data(), 2, 2, CGE_FORMAT_RGBA_INT8)) return false;
    handler.processingFilters();
    std::array<Pixel, 4> output{};
    if (!handler.getOutputBufferData(output.data(), CGE_FORMAT_RGBA_INT8)) return false;
    for (Pixel pixel : output)
        if (!equal(pixel, expected)) return false;
    return glGetError() == GL_NO_ERROR;
}

static NSDictionary* smoke()
{
    EAGLContext* context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
    if (!context || ![EAGLContext setCurrentContext:context])
        return @{@"context": @NO};
    if (!cgeInitialize(2, 2, CGEGlobalConfig::CGE_INIT_LEAST))
        return @{@"context": @YES, @"initialized": @NO};

    GLuint inputs[] = {texture({100, 20, 60, 255}), texture({200, 150, 30, 128})};
    GLuint originals[] = {inputs[0], inputs[1]};
    const Pixel source = {40, 80, 120, 255};
    std::array<Pixel, 4> pixels = {source, source, source, source};
    BOOL created = NO, initial = NO, updated = NO, invalid = NO, preserved = NO,
         passedThrough = NO, transfer = NO, borrowed = NO, invalidated = NO,
         feedback = NO;
    {
        CGEImageHandler handler;
        BOOL initialized = handler.initWithRawBufferData(pixels.data(), 2, 2,
                                                          CGE_FORMAT_RGBA_INT8, false);
        CGEMultiInputFilterWrapper* wrapper =
            [CGEMultiInputFilterWrapper createWithVertexShader:nullptr
                    fragmentShader:shader inputTextures:inputs count:2];
        created = initialized && wrapper != nil;
        if (created)
        {
            void* address = [wrapper takeNativeFilter];
            transfer = address != nullptr && [wrapper takeNativeFilter] == nullptr;
            if (address != nullptr)
            {
                handler.addImageFilter(static_cast<CGEImageFilterInterfaceAbstract*>(address));
                initial = render(handler, {40, 20, 30, 128});
                GLuint swapped[] = {inputs[1], inputs[0]};
                updated = [wrapper updateInputTextures:swapped count:2] &&
                    render(handler, {40, 150, 60, 255});
                GLuint bad[] = {0, inputs[1]};
                GLint units = 0;
                glGetIntegerv(GL_MAX_TEXTURE_IMAGE_UNITS, &units);
                invalid = ![wrapper updateInputTextures:nullptr count:2] &&
                    ![wrapper updateInputTextures:inputs count:1] &&
                    ![wrapper updateInputTextures:bad count:2] &&
                    [CGEMultiInputFilterWrapper createWithVertexShader:nullptr fragmentShader:shader
                        inputTextures:inputs count:0] == nil &&
                    [CGEMultiInputFilterWrapper createWithVertexShader:nullptr fragmentShader:shader
                        inputTextures:inputs count:1] == nil &&
                    [CGEMultiInputFilterWrapper createWithVertexShader:nullptr fragmentShader:shader
                        inputTextures:inputs count:static_cast<NSUInteger>(units)] == nil;
                preserved = render(handler, {40, 150, 60, 255});
                // processingFilters swaps buffer and target; after the swap this
                // extra sampler aliases the destination, so copy source instead.
                GLuint alias[] = {handler.getBufferTextureID(), inputs[0]};
                feedback = [wrapper updateInputTextures:alias count:2] &&
                    render(handler, source);
                [wrapper updateInputTextures:swapped count:2];
                glDeleteTextures(1, &inputs[1]);
                passedThrough = render(handler, source);
                [wrapper invalidate]; // before the handler destroys its filter
                invalidated = wrapper.nativeAddress == nullptr &&
                              ![wrapper updateInputTextures:inputs count:2];
                handler.clearImageFilters();
                borrowed = glIsTexture(originals[0]) == GL_TRUE;
            }
            else [wrapper invalidate];
        }
    }
    glDeleteTextures(1, &inputs[0]);
    if (glIsTexture(inputs[1])) glDeleteTextures(1, &inputs[1]);
    cgeCleanup();
    [EAGLContext setCurrentContext:nil];
    return @{@"context": @YES, @"created": @(created), @"initial": @(initial),
             @"updated": @(updated), @"invalid": @(invalid), @"preserved": @(preserved),
             @"feedback": @(feedback), @"passthrough": @(passedThrough),
             @"transfer": @(transfer), @"borrowed": @(borrowed), @"invalidated": @(invalidated)};
}

@interface SmokeAppDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow* window;
@end
@implementation SmokeAppDelegate
- (BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)options
{
    NSDictionary* result = smoke();
    NSString* documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSData* data = [NSJSONSerialization dataWithJSONObject:result options:NSJSONWritingPrettyPrinted error:nil];
    [data writeToFile:[documents stringByAppendingPathComponent:@"multi-input-smoke.json"] atomically:YES];
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [[UIViewController alloc] init];
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char** argv)
{
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(SmokeAppDelegate.class));
    }
}
