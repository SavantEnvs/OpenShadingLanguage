// Shared helpers for the OSL fuzz harnesses.
#pragma once
#include <OpenImageIO/errorhandler.h>
#include <climits>
#include <cstdlib>
#include <string>
#include <unistd.h>

// Swallow diagnostics: malformed input produces a flood of errors, which
// would only slow the fuzzer down.
class QuietErrorHandler final : public OIIO::ErrorHandler {
public:
    void operator()(int, const std::string&) override {}
};

// The directory holding stdosl.h, found relative to the harness binary
// (binaries live in /mayhem, stdosl.h in /mayhem/src/shaders) so no absolute
// path is baked in.
inline std::string
stdosl_dir()
{
    char buf[PATH_MAX];
    ssize_t n = readlink("/proc/self/exe", buf, sizeof(buf) - 1);
    std::string exe = n > 0 ? std::string(buf, n) : std::string(".");
    std::string dir = exe.substr(0, exe.find_last_of('/'));
    return dir + "/src/shaders/stdosl.h";
}

// An empty directory under $TMPDIR (default /tmp), made once per process, to
// use as the ShadingSystem's "searchpath:shader" so Shader() never finds a
// .oso file outside the input (with no search path it tries ".").
inline std::string
empty_scratch_dir()
{
    const char* t = getenv("TMPDIR");
    std::string tmpl = std::string(t && *t ? t : "/tmp") + "/osl-fuzz-XXXXXX";
    char* d = mkdtemp(&tmpl[0]);
    return d ? std::string(d) : tmpl;
}
