# Debounce

Debounce is a macOS menu bar app that suppresses repeated key presses within a configurable time window.

## Install

```sh
brew tap rybkr/tap
brew install --HEAD debounce
```

Run it with:

```sh
debounce
```

Grant Accessibility access to Debounce in System Settings.

## Config

Debounce reads config from:

```text
~/.config/debounce/config.toml
```

Example:

```toml
enabled = true
threshold_ms = 30

[keys]
space = 60
0 = 45
```

Use the menu bar item to pause, change the threshold, reload config, or open settings.

## Build

```sh
make app
make install
```

Clean build output:

```sh
make clean
```
