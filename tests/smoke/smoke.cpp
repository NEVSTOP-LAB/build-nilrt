#include <stdexcept>
#include <string>

extern "C" int nilrt_cpp_at(const char* text, unsigned position)
{
    try {
        return static_cast<unsigned char>(std::string(text).at(position));
    } catch (const std::out_of_range&) {
        return -1;
    }
}
