// Light path expressions: AccumAutomata::addRule (lpeparse.cpp) and
// compile() (lpexp.cpp NFA -> automata.cpp DFA). One rule per input line,
// set up the way renderers do (custom event and scattering labels, as in
// upstream's accum_test.cpp).
#include <OSL/accum.h>
#include <cstddef>
#include <cstdint>
#include <string>

extern "C" int
LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
    std::string in((const char*)data, size);
    OSL::AccumAutomata automata;
    automata.addEventType(OSL::ustring("U"));
    automata.addScatteringType(OSL::ustring("Y"));
    size_t start = 0;
    int idx      = 0;
    while (start <= in.size()) {
        size_t end = in.find('\n', start);
        if (end == std::string::npos)
            end = in.size();
        std::string line = in.substr(start, end - start);
        // Input framing: one rule per line, blank lines carry no rule (a
        // renderer would not register an AOV without an expression). Note an
        // empty pattern parses without error to a null expression that
        // compile() then dereferences (lpexp.cpp Rule::genAuto) -- reported
        // with this integration rather than fuzzed on every input.
        if (!line.empty()) {
            // addRule takes a C string: an embedded NUL just ends the pattern.
            automata.addRule(line.c_str(), idx, (idx & 1) != 0);
            ++idx;
        }
        start = end + 1;
    }
    automata.compile();
    return 0;
}
