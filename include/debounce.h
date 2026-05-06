#ifndef DEBOUNCE_H_F524C45620019BE2
#define DEBOUNCE_H_F524C45620019BE2

#include <CoreGraphics/CoreGraphics.h>
#include <stdbool.h>
#include <stdint.h>

#if defined(__cplusplus)
#define DEBOUNCE_NODISCARD [[nodiscard]]
#elif defined(__GNUC__) || defined(__clang__)
#define DEBOUNCE_NODISCARD __attribute__((warn_unused_result))
#else
#define DEBOUNCE_NODISCARD
#endif

enum {
    DEBOUNCE_MAX_KEYS   = 256,
    DEBOUNCE_DEFAULT_MS = 30,
    DEBOUNCE_MIN_MS     = 1,
    DEBOUNCE_MAX_MS     = 500,
};

#define DEBOUNCE_CONFIG_PATH "~/.config/debounce/config.toml"

#if defined(__cplusplus)
extern "C" {
#endif

typedef struct {
    uint32_t threshold_ms;
    uint32_t key_threshold_ms[DEBOUNCE_MAX_KEYS];
    bool     enabled;
} DebounceConfig;

typedef struct {
    uint64_t       last_time[DEBOUNCE_MAX_KEYS];
    CGKeyCode      last_key;
    DebounceConfig config;
} DebounceState;

DEBOUNCE_NODISCARD bool eventtap_start(DebounceState *state);
void                    eventtap_stop(void);

CGEventRef eventtap_callback(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *refcon);

bool     debounce_should_suppress(DebounceState *state, CGKeyCode key);
void     debounce_record_keydown(DebounceState *state, CGKeyCode key);
uint32_t debounce_threshold_for_key(const DebounceConfig *config, CGKeyCode key);

uint64_t time_now_ms(void);
uint64_t time_elapsed_ms(uint64_t since);

DEBOUNCE_NODISCARD bool config_load(const char *path, DebounceConfig *out);
void                    config_defaults(DebounceConfig *out);
void                    config_print(const DebounceConfig *config);

#if defined(__cplusplus)
}
#endif

#undef DEBOUNCE_NODISCARD

#endif // DEBOUNCE_H_F524C45620019BE2
