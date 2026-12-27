#import "cgeMultiInputFilterWrapper.h"
#include "cgeMultiInputFilter.h"

@interface CGEMultiInputFilterWrapper ()
{
    CGE::CGEMultiInputFilter* _filter;
    BOOL _ownsFilter;
}
@end

@implementation CGEMultiInputFilterWrapper
+ (instancetype)createWithVertexShader:(const char*)vertexShader
                        fragmentShader:(const char*)fragmentShader
                         inputTextures:(const GLuint*)textures
                                 count:(NSUInteger)count
{
    if ([EAGLContext currentContext] == nil)
        return nil;
    CGEMultiInputFilterWrapper* wrapper = [[self alloc] init];
    wrapper->_filter = CGE::CGEMultiInputFilter::create(vertexShader, fragmentShader, textures, count);
    wrapper->_ownsFilter = wrapper->_filter != nullptr;
    return wrapper->_ownsFilter ? wrapper : nil;
}
- (void*)nativeAddress { return _filter; }
- (BOOL)updateInputTextures:(const GLuint*)textures count:(NSUInteger)count
{
    return _filter != nullptr && [EAGLContext currentContext] != nil &&
        _filter->updateInputTextures(textures, count);
}
- (void*)takeNativeFilter
{
    if (!_ownsFilter)
        return nullptr;
    _ownsFilter = NO;
    return _filter;
}
- (void)invalidate
{
    if (_ownsFilter)
        delete _filter;
    _ownsFilter = NO;
    _filter = nullptr;
}
- (void)dealloc { [self invalidate]; }
@end
