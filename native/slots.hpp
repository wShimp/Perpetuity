#pragma once

#include <charconv>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <limits>
#include <string>
#include <string_view>

namespace inperpetuity::slots {
using std::string_view;

struct Loaded {
    unsigned generation = 0;
    char slot[9]{};

    string_view json(char (&out)[64]) const noexcept {
        // slot only contains a validated SARCnnnn name or the empty string.
        const int n = std::snprintf(out, sizeof(out), R"({"generation":%u,"slot":"%s"})",
                                    generation, slot);
        return {out, static_cast<std::size_t>(n)};
    }
};

inline bool consume(string_view& text, string_view prefix) noexcept {
    if (!text.starts_with(prefix)) return false;
    text.remove_prefix(prefix.size());
    return true;
}

// VISE 0.5.0 core/src/save_blob.cpp, on_story_read. A same-load row
// confirms the preceding read and does not advance the generation.
inline bool record(string_view line, Loaded& last) noexcept {
    const auto slot = line.substr(0, 8);
    if (slot.size() != 8 || !slot.starts_with("SARC") ||
        slot.find_first_not_of("0123456789", 4) != string_view::npos) return false;
    line.remove_prefix(8);
    if (!consume(line, " read by the title (") ||
        !(consume(line, "read_async") || consume(line, "read_blobs")) ||
        !consume(line, ", caller +0x")) return false;
    unsigned long long caller{};
    const char* const end = line.data() + line.size();
    const auto address = std::from_chars(line.data(), end, caller, 16);
    if (address.ec != std::errc{}) return false;
    line = string_view(address.ptr, end);
    if (!consume(line, "): ")) return false;
    unsigned found{};
    const auto count = std::from_chars(line.data(), end, found);
    if (count.ec != std::errc{}) return false;
    line = string_view(count.ptr, end);
    if (!consume(line, " of ours, ")) return false;
    if (line == "same load") return last.generation && slot == last.slot;
    if (line != "new generation" || last.generation == std::numeric_limits<unsigned>::max())
        return false;
    ++last.generation;
    std::memcpy(last.slot, slot.data(), slot.size());
    return true;
}

// VISE 0.5.0 prints the root alone. 0.7.1 and later add a version first.
// Keep rejecting ambiguous headers, including those following a valid session.
inline bool bootstrap(string_view line) noexcept {
    if (consume(line, "; version=")) {
        for (int i = 0; i != 3; ++i) {
            if (i && !consume(line, ".")) return false;
            const auto n = line.find_first_not_of("0123456789");
            if (n == 0 || n == string_view::npos || n > 10) return false;
            line.remove_prefix(n);
        }
    }
    return consume(line, "; root=") && !line.empty();
}

inline Loaded parse(std::istream& log) {
    Loaded last{};
    bool valid = false;
    std::string raw;
    while (std::getline(log, raw)) {
        // The logger flushes complete lines. A partial snapshot needs a retry.
        if (log.eof()) return {};
        string_view line(raw);
        if (line.ends_with('\r')) line.remove_suffix(1);
        if (consume(line, "[INFO] vise_core bootstrap started")) {
            last = {};
            valid = bootstrap(line);
        } else if (valid && consume(line, "[INFO] save blob: playthrough reset; cleared blobs, generation ")) {
            // VISE advances the counter without loading a story slot. Never
            // reuse the old campaign while waiting for the next title read.
            unsigned generation{};
            const auto end = line.data() + line.size();
            const auto parsed = std::from_chars(line.data(), end, generation);
            valid = parsed.ec == std::errc{} && parsed.ptr == end && generation != 0
                 && generation == last.generation + 1;
            last = {};
            last.generation = generation;
        } else if (valid && consume(line, "[INFO] save blob: ") &&
                   line.find(" read by the title") != string_view::npos) {
            // Ignore writes and late reads. A malformed title read makes
            // generation counting ambiguous until the next bootstrap.
            valid = record(line, last);
        }
    }
    return valid && last.slot[0] && log.eof() && !log.bad() ? last : Loaded{};
}

inline Loaded read(const std::filesystem::path& path) {
    std::ifstream log(path, std::ios::binary);
    return log ? parse(log) : Loaded{};
}
} // namespace inperpetuity::slots
