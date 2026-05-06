#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>

#include "debounce.h"

#include <cstring>

#ifndef DEBOUNCE_VERSION
#define DEBOUNCE_VERSION "0.1.0"
#endif

namespace {

NSString *ConfigPath(void) {
    return [@(DEBOUNCE_CONFIG_PATH) stringByExpandingTildeInPath];
}

BOOL HasAccessibilityTrust(BOOL prompt) {
    NSDictionary *options = @{
        (__bridge NSString *)kAXTrustedCheckOptionPrompt: @(prompt),
    };
    return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
}

} // namespace

@interface DebounceAppDelegate : NSObject <NSApplicationDelegate> {
  @private
    NSStatusItem *_statusItem;
    NSMenuItem *_statusMenuItem;
    NSMenuItem *_enabledMenuItem;
    NSMenuItem *_thresholdMenuItem;
    NSTimer *_retryTimer;
    DebounceState _state;
    BOOL _tapRunning;
}
@end

@implementation DebounceAppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;

    std::memset(&_state, 0, sizeof(_state));
    const bool loaded = config_load(nullptr, &_state.config);
    (void)loaded;

    [self buildStatusItem];
    [self ensureEventTapRunningWithPrompt:YES];

    _retryTimer = [NSTimer timerWithTimeInterval:2.0
                                          target:self
                                        selector:@selector(retryEventTap:)
                                        userInfo:nil
                                         repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:_retryTimer forMode:NSRunLoopCommonModes];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    (void)notification;
    [_retryTimer invalidate];
    eventtap_stop();
}

- (void)buildStatusItem {
    _statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];

    if (@available(macOS 11.0, *)) {
        NSImage *image = [NSImage imageWithSystemSymbolName:@"keyboard"
                                   accessibilityDescription:@"Debounce"];
        if (image != nil) {
            [image setTemplate:YES];
            _statusItem.button.image = image;
        } else {
            _statusItem.button.title = @"DB";
        }
    } else {
        _statusItem.button.title = @"DB";
    }

    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Debounce"];

    _statusMenuItem = [[NSMenuItem alloc] initWithTitle:@"Starting" action:nil keyEquivalent:@""];
    _statusMenuItem.enabled = NO;
    [menu addItem:_statusMenuItem];
    [menu addItem:[NSMenuItem separatorItem]];

    _enabledMenuItem = [[NSMenuItem alloc] initWithTitle:@"Enabled"
                                                  action:@selector(toggleEnabled:)
                                           keyEquivalent:@""];
    _enabledMenuItem.target = self;
    [menu addItem:_enabledMenuItem];

    _thresholdMenuItem = [[NSMenuItem alloc] initWithTitle:@"Threshold" action:nil keyEquivalent:@""];
    NSMenu *thresholdMenu = [[NSMenu alloc] initWithTitle:@"Threshold"];
    for (NSNumber *value in @[ @15, @30, @50, @75, @100, @150 ]) {
        NSString *title = [NSString stringWithFormat:@"%@ ms", value];
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title
                                                      action:@selector(setThreshold:)
                                               keyEquivalent:@""];
        item.target = self;
        item.representedObject = value;
        [thresholdMenu addItem:item];
    }
    _thresholdMenuItem.submenu = thresholdMenu;
    [menu addItem:_thresholdMenuItem];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *reloadItem = [[NSMenuItem alloc] initWithTitle:@"Reload Configuration"
                                                        action:@selector(reloadConfiguration:)
                                                 keyEquivalent:@""];
    reloadItem.target = self;
    [menu addItem:reloadItem];

    NSMenuItem *configItem = [[NSMenuItem alloc] initWithTitle:@"Open Configuration Folder"
                                                        action:@selector(openConfigFolder:)
                                                 keyEquivalent:@""];
    configItem.target = self;
    [menu addItem:configItem];

    NSMenuItem *accessibilityItem = [[NSMenuItem alloc] initWithTitle:@"Open Accessibility Settings"
                                                               action:@selector(openAccessibilitySettings:)
                                                        keyEquivalent:@""];
    accessibilityItem.target = self;
    [menu addItem:accessibilityItem];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *quitItem = [[NSMenuItem alloc] initWithTitle:@"Quit Debounce"
                                                      action:@selector(quit:)
                                               keyEquivalent:@"q"];
    quitItem.target = self;
    [menu addItem:quitItem];

    _statusItem.menu = menu;
    [self updateMenu];
}

- (void)ensureEventTapRunningWithPrompt:(BOOL)prompt {
    if (!_state.config.enabled) {
        if (_tapRunning) {
            eventtap_stop();
            _tapRunning = NO;
        }
        [self updateMenu];
        return;
    }

    if (!HasAccessibilityTrust(prompt)) {
        if (_tapRunning) {
            eventtap_stop();
            _tapRunning = NO;
        }
        [self updateMenu];
        return;
    }

    if (!_tapRunning) {
        _tapRunning = eventtap_start(&_state);
    }

    [self updateMenu];
}

- (void)updateMenu {
    const BOOL trusted = HasAccessibilityTrust(NO);
    NSString *status = nil;

    if (!_state.config.enabled) {
        status = @"Paused";
    } else if (!trusted) {
        status = @"Needs Accessibility Permission";
    } else if (!_tapRunning) {
        status = @"Event Tap Failed";
    } else {
        status = [NSString stringWithFormat:@"Active (%u ms)", _state.config.threshold_ms];
    }

    _statusMenuItem.title = status;
    _enabledMenuItem.state = _state.config.enabled ? NSControlStateValueOn : NSControlStateValueOff;
    _thresholdMenuItem.enabled = _state.config.enabled;

    for (NSMenuItem *item in _thresholdMenuItem.submenu.itemArray) {
        const uint32_t value = [item.representedObject unsignedIntValue];
        item.state = value == _state.config.threshold_ms ? NSControlStateValueOn : NSControlStateValueOff;
    }

    if (_statusItem.button.image == nil) {
        _statusItem.button.title = trusted ? @"DB" : @"DB!";
    }
    _statusItem.button.toolTip = status;
}

- (void)retryEventTap:(NSTimer *)timer {
    (void)timer;
    [self ensureEventTapRunningWithPrompt:NO];
}

- (void)toggleEnabled:(id)sender {
    (void)sender;
    _state.config.enabled = !_state.config.enabled;
    [self ensureEventTapRunningWithPrompt:YES];
}

- (void)setThreshold:(NSMenuItem *)sender {
    _state.config.threshold_ms = [sender.representedObject unsignedIntValue];
    [self updateMenu];
}

- (void)reloadConfiguration:(id)sender {
    (void)sender;
    const bool loaded = config_load(nullptr, &_state.config);
    (void)loaded;
    std::memset(_state.last_time, 0, sizeof(_state.last_time));
    _state.last_key = 0;
    [self ensureEventTapRunningWithPrompt:YES];
}

- (void)openConfigFolder:(id)sender {
    (void)sender;
    NSString *folder = [ConfigPath() stringByDeletingLastPathComponent];
    [[NSFileManager defaultManager] createDirectoryAtPath:folder
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    [[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:folder]];
}

- (void)openAccessibilitySettings:(id)sender {
    (void)sender;
    HasAccessibilityTrust(YES);

    NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"];
    if (![[NSWorkspace sharedWorkspace] openURL:url]) {
        [[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:@"/System/Applications/System Settings.app"]];
    }
}

- (void)quit:(id)sender {
    (void)sender;
    [NSApp terminate:nil];
}

@end

int main(int argc, const char *argv[]) {
    (void)argc;
    (void)argv;

    @autoreleasepool {
        NSApplication *application = [NSApplication sharedApplication];
        DebounceAppDelegate *delegate = [[DebounceAppDelegate alloc] init];
        application.delegate = delegate;
        [application setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [application run];
    }

    return 0;
}
