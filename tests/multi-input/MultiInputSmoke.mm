#import <UIKit/UIKit.h>
#import <OpenGLES/EAGL.h>
#import <cge/cge.h>

#include <array>
#include <cmath>
#include <cstdio>

using namespace CGE;
using Pixel = std::array<GLubyte, 4>;
using Grid = std::array<Pixel, 4>;
static const char* shader =
    "precision mediump float; varying vec2 textureCoordinate;"
    "uniform sampler2D inputImageTexture; uniform sampler2D inputTexture0;"
    "uniform sampler2D inputTexture1;"
    "void main(){vec4 s=texture2D(inputImageTexture,textureCoordinate);"
    "vec4 a=texture2D(inputTexture0,textureCoordinate);"
    "vec4 b=texture2D(inputTexture1,textureCoordinate);"
    "gl_FragColor=vec4(s.r,a.g,b.b,b.a);}";

static GLuint textureGrid(const Grid& pixels)
{
    GLuint name = 0;
    glGenTextures(1, &name);
    glBindTexture(GL_TEXTURE_2D, name);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 2, 2, 0, GL_RGBA, GL_UNSIGNED_BYTE, pixels.data());
    return name;
}
static GLuint texture(Pixel pixel)
{
    return textureGrid({pixel, pixel, pixel, pixel});
}
static bool equal(Pixel actual, Pixel expected)
{
    for (size_t i = 0; i < actual.size(); ++i)
        if (std::abs(int(actual[i]) - int(expected[i])) > 2) return false;
    return true;
}
static bool render(CGEImageHandler& handler, Pixel source, Pixel expected)
{
    std::array<Pixel, 4> pixels = {source, source, source, source};
    if (!handler.updateData(pixels.data(), 2, 2, CGE_FORMAT_RGBA_INT8)) return false;
    handler.processingFilters();
    std::array<Pixel, 4> output{};
    if (!handler.getOutputBufferData(output.data(), CGE_FORMAT_RGBA_INT8)) return false;
    for (Pixel pixel : output)
        if (!equal(pixel, expected)) return false;
    return glGetError() == GL_NO_ERROR;
}

static bool renderGrid(CGEImageHandler& handler, const Grid& source,
                       const Grid& a, const Grid& b)
{
    if (!handler.updateData(source.data(), 2, 2, CGE_FORMAT_RGBA_INT8)) return false;
    handler.processingFilters();
    Grid actual{};
    if (!handler.getOutputBufferData(actual.data(), CGE_FORMAT_RGBA_INT8)) return false;
    bool match = true;
    for (size_t i = 0; i < source.size(); ++i)
    {
        Pixel expected = {source[i][0], a[i][1], b[i][2], b[i][3]};
        if (!equal(actual[i], expected))
        {
            std::fprintf(stderr, "pixel %zu: actual %u,%u,%u,%u expected %u,%u,%u,%u\n", i,
                         actual[i][0], actual[i][1], actual[i][2], actual[i][3],
                         expected[0], expected[1], expected[2], expected[3]);
            match = false;
        }
    }
    return match && glGetError() == GL_NO_ERROR;
}

static NSDictionary* spatialSmoke()
{
    // Raw glTexImage2D/glReadPixels share bottom-row-first ordering.
    // Every corner differs; both swaps and vertical/horizontal mirroring fail.
    const Grid source = {{{12, 1, 2, 255}, {42, 3, 4, 255},
                          {82, 5, 6, 255}, {112, 7, 8, 255}}};
    const Grid a = {{{1, 19, 31, 63}, {2, 59, 71, 99},
                     {3, 119, 131, 159}, {4, 179, 191, 219}}};
    const Grid b = {{{5, 29, 39, 73}, {6, 69, 79, 109},
                     {7, 129, 139, 169}, {8, 189, 199, 229}}};
    GLuint names[] = {textureGrid(a), textureGrid(b)};
    bool first = false, second = false, retained = false;
    {
        CGEImageHandler handler;
        if (handler.initWithRawBufferData(source.data(), 2, 2, CGE_FORMAT_RGBA_INT8, false))
        {
            CGEMultiInputFilter* filter = CGEMultiInputFilter::create(nullptr, shader, names, 2);
            if (filter)
            {
                handler.addImageFilter(filter);
                first = renderGrid(handler, source, a, b);
                GLuint swapped[] = {names[1], names[0]};
                second = filter->updateInputTextures(swapped, 2) &&
                         renderGrid(handler, source, b, a);
                handler.clearImageFilters();
                retained = glIsTexture(names[0]) && glIsTexture(names[1]);
            }
        }
    }
    glDeleteTextures(2, names);
    return @{@"orientation": @(first), @"orientationSwap": @(second),
             @"orientationBorrowed": @(retained)};
}

static NSDictionary* uniformSmoke()
{
    static const char* gainShader =
        "precision mediump float; varying vec2 textureCoordinate;"
        "uniform sampler2D inputImageTexture; uniform sampler2D inputTexture0;"
        "uniform sampler2D inputTexture1; uniform float gain; uniform ivec3 offset;"
        "void main(){vec4 s=texture2D(inputImageTexture,textureCoordinate);"
        "vec4 a=texture2D(inputTexture0,textureCoordinate);"
        "vec4 b=texture2D(inputTexture1,textureCoordinate);"
        "gl_FragColor=vec4(vec3(s.r,a.g,b.b)*gain+vec3(offset)/255.0,b.a);}";
    const Pixel source = {40, 80, 120, 255};
    const Grid pixels = {source, source, source, source};
    GLuint names[] = {texture({100, 80, 60, 255}), texture({200, 150, 100, 128})};
    GLuint decoy = texture({222, 224, 226, 228});
    bool initial = false, updated = false, reserved = false,
         intVector = false, intVectorUpdate = false;
    {
        CGEImageHandler handler;
        if (handler.initWithRawBufferData(pixels.data(), 2, 2, CGE_FORMAT_RGBA_INT8, false))
        {
            CGEMultiInputFilter* filter = CGEMultiInputFilter::create(nullptr, gainShader, names, 2);
            if (filter)
            {
                handler.addImageFilter(filter);
                auto* params = new UniformParameters();
                params->pushf("gain", 1.0f);
                filter->setAdditionalUniformParameter(params); // filter owns params
                initial = render(handler, source, {40, 80, 100, 128});

                params->getDataPointerByName("gain")->setValuesf(0.5f);
                updated = render(handler, {120, 20, 40, 255}, {60, 40, 50, 128});

                // The legacy sampler helper starts at GL_TEXTURE2. Even if
                // it tries assigning reserved sampler names, this filter's
                // own source/auxiliary bindings take precedence.
                params->pushSampler2D("inputImageTexture", &decoy, 0);
                params->pushSampler2D("inputTexture1", &decoy, 0);
                reserved = render(handler, {160, 30, 10, 255}, {80, 40, 50, 128});
                GLint activeTexture = 0;
                glGetIntegerv(GL_ACTIVE_TEXTURE, &activeTexture);
                reserved = reserved && activeTexture == GL_TEXTURE0 && glGetError() == GL_NO_ERROR;

                // The third integer component must not read the unused fourth slot.
                params->pushi("offset", 10, 20, 30);
                intVector = render(handler, source, {30, 60, 80, 128});
                params->getDataPointerByName("offset")->setValuesi(30, 10, 5);
                intVectorUpdate = render(handler, {120, 20, 40, 255}, {90, 50, 55, 128});
                handler.clearImageFilters();
            }
        }
    }
    glDeleteTextures(2, names);
    glDeleteTextures(1, &decoy);
    return @{@"uniformGain": @(initial), @"uniformGainUpdate": @(updated),
             @"reservedSamplerUnits": @(reserved), @"intVector": @(intVector),
             @"intVectorUpdate": @(intVectorUpdate)};
}

static NSDictionary* smoke()
{
    [CGESharedGLContext useGlobalGLContext];
    EAGLContext* context = [EAGLContext currentContext];
    if (!context || context.API != kEAGLRenderingAPIOpenGLES2)
        return @{@"context": @NO};
    const GLubyte* version = glGetString(GL_VERSION);
    if (!version) return @{@"context": @NO};
    NSString* glVersion = [NSString stringWithUTF8String:reinterpret_cast<const char*>(version)];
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
                initial = render(handler, source, {40, 20, 30, 128});
                GLuint swapped[] = {inputs[1], inputs[0]};
                updated = [wrapper updateInputTextures:swapped count:2] &&
                    render(handler, source, {40, 150, 60, 255});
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
                preserved = render(handler, source, {40, 150, 60, 255});
                // processingFilters swaps buffer and target; after the swap this
                // extra sampler aliases the destination, so copy source instead.
                GLuint alias[] = {handler.getBufferTextureID(), inputs[0]};
                feedback = [wrapper updateInputTextures:alias count:2] &&
                    render(handler, source, source);
                [wrapper updateInputTextures:swapped count:2];
                glDeleteTextures(1, &inputs[1]);
                // A different source proves that fallback actually draws rather than
                // leaving the previous feedback-copy pixels in the destination.
                const Pixel deletedSource = {120, 24, 180, 220};
                passedThrough = render(handler, deletedSource, deletedSource);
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
    NSDictionary* spatial = spatialSmoke();
    NSDictionary* uniforms = uniformSmoke();
    cgeCleanup();
    [CGESharedGLContext clearGlobalGLContext];
    return @{@"context": @YES, @"glVersion": glVersion, @"created": @(created),
             @"uniformGain": uniforms[@"uniformGain"],
             @"uniformGainUpdate": uniforms[@"uniformGainUpdate"],
             @"reservedSamplerUnits": uniforms[@"reservedSamplerUnits"],
             @"intVector": uniforms[@"intVector"],
             @"intVectorUpdate": uniforms[@"intVectorUpdate"],
             @"orientation": spatial[@"orientation"],
             @"orientationSwap": spatial[@"orientationSwap"],
             @"orientationBorrowed": spatial[@"orientationBorrowed"], @"initial": @(initial),
             @"updated": @(updated), @"invalid": @(invalid), @"preserved": @(preserved),
             @"feedback": @(feedback), @"passthrough": @(passedThrough),
             @"transfer": @(transfer), @"borrowed": @(borrowed), @"invalidated": @(invalidated)};
}

@interface SmokeSceneDelegate : UIResponder <UIWindowSceneDelegate>
@property(nonatomic, strong) UIWindow* window;
@end
@implementation SmokeSceneDelegate
- (void)scene:(UIScene*)scene willConnectToSession:(UISceneSession*)session options:(UISceneConnectionOptions*)options
{
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene*)scene];
    self.window.rootViewController = [[UIViewController alloc] init];
    [self.window makeKeyAndVisible];
}
- (void)sceneDidBecomeActive:(UIScene*)scene
{
    static BOOL ran = NO;
    if (ran) return;
    ran = YES;
    NSDictionary* result = smoke();
    NSString* documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSError* error = nil;
    NSData* data = [NSJSONSerialization dataWithJSONObject:result options:NSJSONWritingPrettyPrinted error:&error];
    BOOL written = [data writeToFile:[documents stringByAppendingPathComponent:@"multi-input-smoke.json"] options:NSDataWritingAtomic error:&error];
    if (!written) NSLog(@"Smoke result write failed: %@", error);
}
@end

@interface SmokeAppDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation SmokeAppDelegate
- (UISceneConfiguration*)application:(UIApplication*)application configurationForConnectingSceneSession:(UISceneSession*)session options:(UISceneConnectionOptions*)options
{
    UISceneConfiguration* config = [[UISceneConfiguration alloc] initWithName:@"Smoke" sessionRole:session.role];
    config.delegateClass = SmokeSceneDelegate.class;
    return config;
}
@end

int main(int argc, char** argv)
{
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(SmokeAppDelegate.class));
    }
}
