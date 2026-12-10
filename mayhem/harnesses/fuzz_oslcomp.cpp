// OSLCompiler::compile_buffer: the OSL source compiler (clang preprocessor,
// osllex.l, oslgram.y, typecheck, codegen, oso emission), in memory, as oslc
// and the osl.imageio plugin use it.
#include <OSL/oslcomp.h>
#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

#include "quiet_errhandler.h"

static std::string g_stdosl;

extern "C" int
LLVMFuzzerInitialize(int*, char***)
{
    g_stdosl = stdosl_dir();
    return 0;
}

extern "C" int
LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
    QuietErrorHandler eh;
    OSL::OSLCompiler compiler(&eh);
    std::string oso;
    std::vector<std::string> options { "-O2" };
    compiler.compile_buffer(OSL::string_view((const char*)data, size), oso,
                            options, g_stdosl, "fuzz.osl");
    return 0;
}
