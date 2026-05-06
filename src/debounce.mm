#include "debounce.h"

#include <ApplicationServices/ApplicationServices.h>

#include <algorithm>
#include <chrono>
#include <cctype>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <string>
#include <string_view>

namespace {

CFMachPortRef g_event_tap = nullptr;
CFRunLoopSourceRef g_run_loop_source = nullptr;
bool g_suppressed_key_up[DEBOUNCE_MAX_KEYS] = {};

struct KeyName {
    const char *name;
    CGKeyCode code;
};

constexpr KeyName kKeyNames[] = {
    {"a", 0}, {"s", 1}, {"d", 2}, {"f", 3}, {"h", 4}, {"g", 5},
    {"z", 6}, {"x", 7}, {"c", 8}, {"v", 9}, {"b", 11}, {"q", 12},
    {"w", 13}, {"e", 14}, {"r", 15}, {"y", 16}, {"t", 17},
    {"one", 18}, {"digit1", 18}, {"two", 19}, {"digit2", 19},
    {"three", 20}, {"digit3", 20}, {"four", 21}, {"digit4", 21},
    {"six", 22}, {"digit6", 22}, {"five", 23}, {"digit5", 23},
    {"equals", 24}, {"equal", 24}, {"nine", 25}, {"digit9", 25},
    {"seven", 26}, {"digit7", 26}, {"minus", 27}, {"hyphen", 27},
    {"eight", 28}, {"digit8", 28}, {"zero", 29}, {"digit0", 29},
    {"right_bracket", 30}, {"o", 31}, {"u", 32}, {"left_bracket", 33},
    {"i", 34}, {"p", 35}, {"return", 36}, {"l", 37}, {"j", 38},
    {"quote", 39}, {"apostrophe", 39}, {"k", 40}, {"semicolon", 41},
    {"backslash", 42}, {"comma", 43}, {"slash", 44}, {"n", 45},
    {"m", 46}, {"period", 47}, {"dot", 47}, {"tab", 48}, {"space", 49},
    {"grave", 50}, {"backtick", 50}, {"delete", 51}, {"backspace", 51},
    {"escape", 53}, {"esc", 53}, {"command", 55}, {"cmd", 55},
    {"shift", 56}, {"caps_lock", 57}, {"capslock", 57}, {"option", 58},
    {"alt", 58}, {"control", 59}, {"ctrl", 59}, {"right_shift", 60},
    {"right_option", 61}, {"right_alt", 61}, {"right_control", 62},
    {"right_ctrl", 62}, {"function", 63}, {"fn", 63},
    {"keypad_decimal", 65}, {"keypad_multiply", 67}, {"keypad_plus", 69},
    {"keypad_clear", 71}, {"keypad_divide", 75}, {"keypad_enter", 76},
    {"keypad_minus", 78}, {"keypad_equals", 81}, {"keypad_0", 82},
    {"keypad_1", 83}, {"keypad_2", 84}, {"keypad_3", 85},
    {"keypad_4", 86}, {"keypad_5", 87}, {"keypad_6", 88},
    {"keypad_7", 89}, {"f20", 90}, {"keypad_8", 91},
    {"keypad_9", 92}, {"f5", 96}, {"f6", 97}, {"f7", 98}, {"f3", 99},
    {"f8", 100}, {"f9", 101}, {"f11", 103}, {"f13", 105},
    {"f16", 106}, {"f14", 107}, {"f10", 109}, {"f12", 111},
    {"f15", 113}, {"help", 114}, {"home", 115}, {"page_up", 116},
    {"pageup", 116}, {"forward_delete", 117}, {"f4", 118}, {"end", 119},
    {"f2", 120}, {"page_down", 121}, {"pagedown", 121}, {"f1", 122},
    {"left", 123}, {"left_arrow", 123}, {"right", 124},
    {"right_arrow", 124}, {"down", 125}, {"down_arrow", 125},
    {"up", 126}, {"up_arrow", 126},
};

std::string trim(std::string_view value) {
    size_t begin = 0;
    while (begin < value.size() && std::isspace(static_cast<unsigned char>(value[begin]))) {
        begin++;
    }

    size_t end = value.size();
    while (end > begin && std::isspace(static_cast<unsigned char>(value[end - 1]))) {
        end--;
    }

    return std::string(value.substr(begin, end - begin));
}

std::string lowercase(std::string value) {
    std::transform(value.begin(), value.end(), value.begin(), [](unsigned char ch) {
        return static_cast<char>(std::tolower(ch));
    });
    return value;
}

std::string unquote(std::string value) {
    if (value.size() >= 2) {
        const char first = value.front();
        const char last = value.back();
        if ((first == '"' && last == '"') || (first == '\'' && last == '\'')) {
            return value.substr(1, value.size() - 2);
        }
    }
    return value;
}

std::string normalize_key_name(std::string value) {
    value = lowercase(unquote(trim(value)));
    for (char &ch : value) {
        if (ch == '-' || ch == ' ') {
            ch = '_';
        }
    }
    return value;
}

bool parse_uint32(std::string_view value, uint32_t *out) {
    if (out == nullptr) {
        return false;
    }

    const std::string text = trim(value);
    if (text.empty() || text[0] == '-') {
        return false;
    }

    char *end = nullptr;
    errno = 0;
    const unsigned long parsed = std::strtoul(text.c_str(), &end, 10);
    if (errno != 0 || end == text.c_str() || *end != '\0' || parsed > UINT32_MAX) {
        return false;
    }

    *out = static_cast<uint32_t>(parsed);
    return true;
}

uint32_t clamp_threshold(uint32_t value) {
    if (value < DEBOUNCE_MIN_MS) {
        return DEBOUNCE_MIN_MS;
    }
    if (value > DEBOUNCE_MAX_MS) {
        return DEBOUNCE_MAX_MS;
    }
    return value;
}

bool parse_bool(std::string_view value, bool *out) {
    if (out == nullptr) {
        return false;
    }

    const std::string text = lowercase(trim(value));
    if (text == "true" || text == "yes" || text == "on" || text == "1") {
        *out = true;
        return true;
    }
    if (text == "false" || text == "no" || text == "off" || text == "0") {
        *out = false;
        return true;
    }

    return false;
}

bool parse_key_code(std::string_view key, CGKeyCode *out) {
    if (out == nullptr) {
        return false;
    }

    const std::string normalized = normalize_key_name(std::string(key));
    if (normalized.empty()) {
        return false;
    }

    const bool numeric = std::all_of(normalized.begin(), normalized.end(), [](unsigned char ch) {
        return std::isdigit(ch) != 0;
    });

    if (numeric) {
        uint32_t parsed = 0;
        if (!parse_uint32(normalized, &parsed) || parsed >= DEBOUNCE_MAX_KEYS) {
            return false;
        }
        *out = static_cast<CGKeyCode>(parsed);
        return true;
    }

    for (const KeyName &entry : kKeyNames) {
        if (normalized == entry.name) {
            *out = entry.code;
            return true;
        }
    }

    return false;
}

bool is_keys_section(const std::string &section) {
    return section == "keys" || section == "key_thresholds" || section == "key_threshold_ms";
}

std::string expand_config_path(const char *path) {
    const char *raw_path = (path != nullptr && path[0] != '\0') ? path : DEBOUNCE_CONFIG_PATH;
    if (raw_path[0] != '~' || (raw_path[1] != '/' && raw_path[1] != '\0')) {
        return raw_path;
    }

    const char *home = std::getenv("HOME");
    if (home == nullptr || home[0] == '\0') {
        return raw_path;
    }

    std::string expanded(home);
    if (raw_path[1] == '/') {
        expanded += raw_path + 1;
    }
    return expanded;
}

} // namespace

bool eventtap_start(DebounceState *state) {
    if (state == nullptr) {
        return false;
    }
    if (g_event_tap != nullptr) {
        return true;
    }

    const CGEventMask mask = CGEventMaskBit(kCGEventKeyDown) | CGEventMaskBit(kCGEventKeyUp);
    g_event_tap = CGEventTapCreate(kCGSessionEventTap,
                                   kCGHeadInsertEventTap,
                                   kCGEventTapOptionDefault,
                                   mask,
                                   eventtap_callback,
                                   state);
    if (g_event_tap == nullptr) {
        return false;
    }

    g_run_loop_source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, g_event_tap, 0);
    if (g_run_loop_source == nullptr) {
        CFRelease(g_event_tap);
        g_event_tap = nullptr;
        return false;
    }

    CFRunLoopAddSource(CFRunLoopGetMain(), g_run_loop_source, kCFRunLoopCommonModes);
    CGEventTapEnable(g_event_tap, true);
    return true;
}

void eventtap_stop(void) {
    if (g_event_tap != nullptr) {
        CGEventTapEnable(g_event_tap, false);
    }

    if (g_run_loop_source != nullptr) {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), g_run_loop_source, kCFRunLoopCommonModes);
        CFRelease(g_run_loop_source);
        g_run_loop_source = nullptr;
    }

    if (g_event_tap != nullptr) {
        CFRelease(g_event_tap);
        g_event_tap = nullptr;
    }

    std::memset(g_suppressed_key_up, 0, sizeof(g_suppressed_key_up));
}

CGEventRef eventtap_callback(CGEventTapProxy, CGEventType type, CGEventRef event, void *refcon) {
    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        if (g_event_tap != nullptr) {
            CGEventTapEnable(g_event_tap, true);
        }
        return event;
    }

    if ((type != kCGEventKeyDown && type != kCGEventKeyUp) || event == nullptr || refcon == nullptr) {
        return event;
    }

    DebounceState *state = static_cast<DebounceState *>(refcon);
    if (!state->config.enabled) {
        return event;
    }

    const int64_t autorepeat = CGEventGetIntegerValueField(event, kCGKeyboardEventAutorepeat);
    if (autorepeat != 0) {
        return event;
    }

    const CGKeyCode key = static_cast<CGKeyCode>(
        CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode));
    if (key >= DEBOUNCE_MAX_KEYS) {
        return event;
    }

    if (type == kCGEventKeyUp) {
        if (g_suppressed_key_up[key]) {
            g_suppressed_key_up[key] = false;
            return nullptr;
        }
        return event;
    }

    if (debounce_should_suppress(state, key)) {
        g_suppressed_key_up[key] = true;
        return nullptr;
    }

    debounce_record_keydown(state, key);
    return event;
}

bool debounce_should_suppress(DebounceState *state, CGKeyCode key) {
    if (state == nullptr || !state->config.enabled || key >= DEBOUNCE_MAX_KEYS) {
        return false;
    }

    const uint64_t last = state->last_time[key];
    if (last == 0) {
        return false;
    }

    return time_elapsed_ms(last) < debounce_threshold_for_key(&state->config, key);
}

void debounce_record_keydown(DebounceState *state, CGKeyCode key) {
    if (state == nullptr || key >= DEBOUNCE_MAX_KEYS) {
        return;
    }

    state->last_time[key] = time_now_ms();
    state->last_key = key;
}

uint32_t debounce_threshold_for_key(const DebounceConfig *config, CGKeyCode key) {
    if (config == nullptr || key >= DEBOUNCE_MAX_KEYS) {
        return DEBOUNCE_DEFAULT_MS;
    }

    const uint32_t per_key = config->key_threshold_ms[key];
    if (per_key != 0) {
        return clamp_threshold(per_key);
    }

    return clamp_threshold(config->threshold_ms);
}

uint64_t time_now_ms(void) {
    using Clock = std::chrono::steady_clock;
    return static_cast<uint64_t>(
        std::chrono::duration_cast<std::chrono::milliseconds>(
            Clock::now().time_since_epoch())
            .count());
}

uint64_t time_elapsed_ms(uint64_t since) {
    const uint64_t now = time_now_ms();
    return now >= since ? now - since : 0;
}

void config_defaults(DebounceConfig *out) {
    if (out == nullptr) {
        return;
    }

    std::memset(out, 0, sizeof(*out));
    out->threshold_ms = DEBOUNCE_DEFAULT_MS;
    out->enabled = true;
}

bool config_load(const char *path, DebounceConfig *out) {
    if (out == nullptr) {
        return false;
    }

    DebounceConfig config;
    config_defaults(&config);

    const std::string resolved_path = expand_config_path(path);
    std::ifstream file(resolved_path);
    if (!file.is_open()) {
        *out = config;
        return false;
    }

    bool ok = true;
    std::string section;
    std::string line;
    while (std::getline(file, line)) {
        const size_t comment = line.find('#');
        if (comment != std::string::npos) {
            line.erase(comment);
        }

        line = trim(line);
        if (line.empty()) {
            continue;
        }

        if (line.front() == '[' && line.back() == ']') {
            section = normalize_key_name(line.substr(1, line.size() - 2));
            continue;
        }

        const size_t separator = line.find('=');
        if (separator == std::string::npos) {
            ok = false;
            continue;
        }

        const std::string key = trim(std::string_view(line).substr(0, separator));
        const std::string value = trim(std::string_view(line).substr(separator + 1));

        if (is_keys_section(section)) {
            CGKeyCode key_code = 0;
            uint32_t threshold = 0;
            if (!parse_key_code(key, &key_code) || !parse_uint32(value, &threshold)) {
                ok = false;
                continue;
            }

            config.key_threshold_ms[key_code] = threshold == 0 ? 0 : clamp_threshold(threshold);
            continue;
        }

        const std::string normalized_key = normalize_key_name(key);
        if (normalized_key == "threshold_ms" || normalized_key == "threshold") {
            uint32_t threshold = 0;
            if (!parse_uint32(value, &threshold)) {
                ok = false;
                continue;
            }
            config.threshold_ms = clamp_threshold(threshold);
            continue;
        }

        if (normalized_key == "enabled") {
            bool enabled = true;
            if (!parse_bool(value, &enabled)) {
                ok = false;
                continue;
            }
            config.enabled = enabled;
            continue;
        }
    }

    *out = config;
    return ok;
}

void config_print(const DebounceConfig *config) {
    if (config == nullptr) {
        return;
    }

    std::printf("enabled = %s\n", config->enabled ? "true" : "false");
    std::printf("threshold_ms = %u\n", config->threshold_ms);
    std::printf("[keys]\n");
    for (uint32_t key = 0; key < DEBOUNCE_MAX_KEYS; key++) {
        if (config->key_threshold_ms[key] != 0) {
            std::printf("%u = %u\n", key, config->key_threshold_ms[key]);
        }
    }
}
