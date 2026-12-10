// OSLQuery::open_bytecode: the .oso bytecode reader (osolex.l / osogram.y via
// OSOReader) used by oslinfo and renderers to inspect compiled shaders.
#include <OSL/oslquery.h>
#include <cstddef>
#include <cstdint>

extern "C" int
LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
    OSL::OSLQuery q;
    if (!q.open_bytecode(OSL::string_view((const char*)data, size)))
        return 0;
    volatile size_t sink = q.shadertype().size() + q.shadername().size();
    for (size_t i = 0; i < q.nparams(); ++i) {
        const OSL::OSLQuery::Parameter* p = q.getparam(i);
        sink += p->name.size() + p->type.c_str()[0] + p->idefault.size()
                + p->fdefault.size() + p->sdefault.size()
                + p->structname.size() + p->fields.size();
        for (const auto& m : p->metadata)
            sink += m.name.size() + m.sdefault.size();
    }
    for (const auto& m : q.metadata())
        sink += m.name.size();
    (void)sink;
    return 0;
}
