// ShadingSystem::LoadMemoryCompiledShader: the execution-side .oso loader
// (OSOReaderToMaster in loadshader.cpp: osolex.l / osogram.y plus building
// the ShaderMaster's symbols, ops, args and resolve_syms) that renderers run
// on every .oso file they are given, followed by Shader() instancing the
// master into a one-layer group, as a renderer does before shading.
//
// Loaded masters are cached by name inside a ShadingSystem, so each input gets
// a fresh ShadingSystem: nothing an input loads is visible to the next one.
// The group is only built, never optimized or executed (no JIT).
#include <OSL/oslexec.h>
#include <OSL/rendererservices.h>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <string>

#include "quiet_errhandler.h"

static QuietErrorHandler g_eh;
static OSL::RendererServices* g_rs = nullptr;
static std::string g_emptydir;

extern "C" int
LLVMFuzzerInitialize(int*, char***)
{
    // The stock RendererServices (no renderer-specific callbacks): enough
    // for loading and instancing, which never execute shader code.
    g_rs        = new OSL::RendererServices();
    g_emptydir  = empty_scratch_dir();
    return 0;
}

extern "C" int
LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
    OSL::ShadingSystem ss(g_rs, nullptr, &g_eh);
    // Shader() looks up unknown names on disk; an empty search path keeps
    // every lookup inside the input.
    ss.attribute("searchpath:shader", g_emptydir);
    if (!ss.LoadMemoryCompiledShader(
            "f", OSL::string_view((const char*)data, size)))
        return 0;
    OSL::ShaderGroupRef g = ss.ShaderGroupBegin("g");
    if (g) {
        ss.Shader(*g, "surface", "f", "l");
        ss.ShaderGroupEnd(*g);
    }
    return 0;
}
