#import <Foundation/Foundation.h>
#import <GLKit/GLKit.h>

// All calls, including destruction, require the filter's owning GL context.
// Additional textures remain owned by the caller, not the filter.
@interface CGEMultiInputFilterWrapper : NSObject
@property(nonatomic, readonly) void* nativeAddress;

+ (instancetype)createWithVertexShader:(const char*)vertexShader
                        fragmentShader:(const char*)fragmentShader
                         inputTextures:(const GLuint*)textures
                                 count:(NSUInteger)count;
- (BOOL)updateInputTextures:(const GLuint*)textures count:(NSUInteger)count;

// Transfer native filter ownership exactly once to a CGE image handler.
// The wrapper may update borrowed inputs until invalidated. Invalidate BEFORE
// the handler replaces or destroys its filter; do not retain a stale address.
- (void*)takeNativeFilter;
- (void)invalidate;
@end
