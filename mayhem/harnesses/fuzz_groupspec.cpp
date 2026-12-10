// ShadingSystem::ShaderGroupBegin(name, usage, groupspec): the serialized
// shader-group parser (param/shader/connect statements, type and value
// parsing, ConnectShaders) used by testshade -group, the osl.imageio plugin's
// .oslgroup files and renderers that store groups as strings.
//
// Two tiny shaders (upstream's testsuite/groupstring a.osl / b.osl) are
// compiled and loaded once at startup so specs can reference real layers;
// each input only builds (and then drops) its own group, so no state that an
// input can change carries over to the next. Shader lookups by name are
// confined to an empty directory, so only a and b can ever resolve.
#include <OSL/oslcomp.h>
#include <OSL/oslexec.h>
#include <OSL/rendererservices.h>
#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

#include "quiet_errhandler.h"

static QuietErrorHandler g_eh;
static OSL::ShadingSystem* g_ss = nullptr;
static OSL::RendererServices* g_rs = nullptr;

static const char* kShaderA
    = "shader a (float Kd = 0.5, output float f_out = 0,\n"
      "          output color c_out = 0, string name = \"x\",\n"
      "          int ia[3] = {1,2,3}, matrix m = 1)\n"
      "{ f_out = Kd; c_out = color (Kd/2, 1, 1); }\n";
static const char* kShaderB
    = "shader b (float f_in = 41, color c_in = 42, closure color cl = 0,\n"
      "          output float f_out = 0)\n"
      "{ f_out = f_in + c_in[0]; }\n";

static void
load(const std::string& stdosl, const char* name, const char* src)
{
    OSL::OSLCompiler c(&g_eh);
    std::string oso;
    if (c.compile_buffer(src, oso, {}, stdosl, std::string(name) + ".osl"))
        g_ss->LoadMemoryCompiledShader(name, oso);
}

extern "C" int
LLVMFuzzerInitialize(int*, char***)
{
    // The stock RendererServices (no renderer-specific callbacks): enough
    // for group construction, which never executes shader code.
    g_rs = new OSL::RendererServices();
    g_ss = new OSL::ShadingSystem(g_rs, nullptr, &g_eh);
    // A spec naming any shader but a/b makes Shader() search for <name>.oso;
    // an empty search path (instead of the default ".") means nothing from
    // disk can be loaded into, and cached by, this long-lived ShadingSystem.
    g_ss->attribute("searchpath:shader", empty_scratch_dir());
    std::string stdosl = stdosl_dir();
    load(stdosl, "a", kShaderA);
    load(stdosl, "b", kShaderB);
    return 0;
}

extern "C" int
LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
    OSL::ShaderGroupRef g = g_ss->ShaderGroupBegin(
        "g", "surface", OSL::string_view((const char*)data, size));
    if (g)
        g_ss->ShaderGroupEnd(*g);
    return 0;
}
