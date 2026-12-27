#include "cgeMultiInputFilter.h"
#include "cgeImageHandler.h"

#include <cstdio>
#include <cstring>
#include <memory>

namespace CGE
{
CGEMultiInputFilter* CGEMultiInputFilter::create(const char* vsh, const char* fsh,
                                                 const GLuint* textures, size_t count)
{
    if (fsh == nullptr || textures == nullptr || count == 0)
        return nullptr;
    GLint units = 0;
    glGetIntegerv(GL_MAX_TEXTURE_IMAGE_UNITS, &units);
    if (units <= 1 || count >= static_cast<size_t>(units))
        return nullptr;
    std::unique_ptr<CGEMultiInputFilter> filter(new CGEMultiInputFilter());
    if (!filter->initShadersFromString(vsh ? vsh : g_vshDefaultWithoutTexCoord, fsh) ||
        !filter->initInputs(count) ||
        !filter->updateInputTextures(textures, count) ||
        !filter->m_passthrough.initShadersFromString(g_vshDefaultWithoutTexCoord, g_fshDefault))
        return nullptr;
    return filter.release();
}

bool CGEMultiInputFilter::initInputs(size_t count)
{
    const GLuint program = m_program.programID();
    if (glGetAttribLocation(program, paramPositionIndexName) != 0)
        return false;
    m_sourceLocation = glGetUniformLocation(program, paramInputImageName);
    m_inputLocations.resize(count, -1);
    GLint active = 0, maxLength = 0;
    glGetProgramiv(program, GL_ACTIVE_UNIFORMS, &active);
    glGetProgramiv(program, GL_ACTIVE_UNIFORM_MAX_LENGTH, &maxLength);
    if (maxLength <= 0)
        return false;
    std::vector<GLchar> name(static_cast<size_t>(maxLength));
    for (GLint i = 0; i < active; ++i)
    {
        GLint size = 0;
        GLenum type = 0;
        glGetActiveUniform(program, static_cast<GLuint>(i), maxLength, nullptr,
                           &size, &type, name.data());
        if (std::strcmp(name.data(), paramInputImageName) == 0)
        {
            if (type != GL_SAMPLER_2D || size != 1)
                return false;
        }
        bool matched = std::strcmp(name.data(), paramInputImageName) == 0;
        for (size_t j = 0; j < count; ++j)
        {
            char expected[32];
            std::snprintf(expected, sizeof(expected), "inputTexture%zu", j);
            if (std::strcmp(name.data(), expected) == 0)
            {
                if (type != GL_SAMPLER_2D || size != 1)
                    return false;
                m_inputLocations[j] = glGetUniformLocation(program, expected);
                matched = true;
            }
        }
        // Do not silently sample undeclared additional textures from unit 0.
        if (!matched && (type == GL_SAMPLER_2D || type == GL_SAMPLER_CUBE ||
                         std::strncmp(name.data(), "inputTexture", 12) == 0))
            return false;
    }
    for (GLint location : m_inputLocations)
        if (location < 0)
            return false;
    return true;
}

bool CGEMultiInputFilter::updateInputTextures(const GLuint* textures, size_t count)
{
    if (textures == nullptr || count != m_inputLocations.size())
        return false;
    for (size_t i = 0; i < count; ++i)
        if (textures[i] == 0 || glIsTexture(textures[i]) != GL_TRUE)
            return false;
    m_inputTextures.assign(textures, textures + count);
    return true;
}

bool CGEMultiInputFilter::inputsValid(GLuint targetTexture) const
{
    if (m_inputTextures.size() != m_inputLocations.size())
        return false;
    for (GLuint texture : m_inputTextures)
        if (texture == targetTexture || glIsTexture(texture) != GL_TRUE)
            return false;
    return true;
}

void CGEMultiInputFilter::render2Texture(CGEImageHandlerInterface* handler,
                                         GLuint srcTexture, GLuint vertexBufferID)
{
    if (handler == nullptr || srcTexture == 0 || srcTexture == handler->getTargetTextureID())
        return;
    glBindBuffer(GL_ARRAY_BUFFER, vertexBufferID);
    if (!inputsValid(handler->getTargetTextureID()))
    {
        m_passthrough.render2Texture(handler, srcTexture, vertexBufferID);
        return;
    }
    handler->setAsTarget();
    m_program.bind();
    // Apply inherited uniforms first; this filter controls sampler units 0..N.
    if (m_uniformParam != nullptr)
        m_uniformParam->assignUniforms(handler, m_program.programID());
    glEnableVertexAttribArray(0);
    glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, nullptr);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, srcTexture);
    if (m_sourceLocation >= 0)
        glUniform1i(m_sourceLocation, 0);
    for (size_t i = 0; i < m_inputTextures.size(); ++i)
    {
        glActiveTexture(GL_TEXTURE1 + static_cast<GLenum>(i));
        glBindTexture(GL_TEXTURE_2D, m_inputTextures[i]);
        glUniform1i(m_inputLocations[i], static_cast<GLint>(i + 1));
    }
    // iOS's CGE vertex ordering uses TRIANGLE_FAN (Android uses STRIP).
    glDrawArrays(GL_TRIANGLE_FAN, 0, 4);
    glActiveTexture(GL_TEXTURE0);
}
} // namespace CGE
