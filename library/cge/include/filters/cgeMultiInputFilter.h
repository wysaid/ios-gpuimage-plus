#ifndef CGE_MULTI_INPUT_FILTER_H
#define CGE_MULTI_INPUT_FILTER_H

#include "cgeImageFilter.h"
#include <cstddef>
#include <vector>

namespace CGE
{
// Custom fragment shader contract: inputImageTexture uses unit 0; additional
// sampler2D uniforms inputTexture0...inputTextureN use units 1...N+1.
// All textures are borrowed, and must remain alive in the owning GL context
// until replaced or the filter is destroyed. The count is fixed at creation.
class CGEMultiInputFilter final : public CGEImageFilterInterface
{
public:
    // A null vertex shader selects the library's standard position-only shader.
    static CGEMultiInputFilter* create(const char* vsh, const char* fsh,
                                       const GLuint* textures, size_t count);
    // Invalid updates leave the previous complete input set unchanged.
    bool updateInputTextures(const GLuint* textures, size_t count);
    void render2Texture(CGEImageHandlerInterface* handler, GLuint srcTexture,
                        GLuint vertexBufferID) override;

private:
    CGEMultiInputFilter() = default;
    bool initInputs(size_t count);
    bool inputsValid(GLuint targetTexture) const;
    std::vector<GLuint> m_inputTextures;
    std::vector<GLint> m_inputLocations;
    GLint m_sourceLocation = -1;
    // If a caller's borrowed texture dies or aliases the destination later,
    // copy the source instead of sampling an incomplete/feedback texture.
    CGEImageFilterInterface m_passthrough;
};
} // namespace CGE

#endif
