# picoruby-unitasr

A pure Ruby implementation of [M5Unit-ASR](https://docs.m5stack.com/ja/unit/Unit%20ASR) driver for PicoRuby.

## Installation

In the build config of your R2P2-ESP32 checkout (`components/picoruby-esp32/build_config/`), pinned to a
commit of this repository:

```ruby
conf.gem github: 'minishibakobo/picoruby-unitasr', checksum_hash: '<commit of minishibakobo/picoruby-unitasr>'
```

## Dependencies

- `picoruby-uart`, which is part of PicoRuby

## Quick Start

```ruby
require 'unitasr'
require 'uart'

asr = UnitASR.new(UART.new(unit: :ESP32_UART1, 
                           baudrate: 115200, 
                           txd_pin: 26, rxd_pin: 32))

# Register command handlers
asr.on(0x17) { puts "pause detected" }
asr.on(0x30) { puts "ok detected" }
asr.on_unknown { |cmd| puts "unknown command: #{cmd}" }

loop do
  asr.update
  sleep_ms 50
end
```

## API Reference

### Initialization

```ruby
asr = UnitASR.new(uart_instance)
```

`new` waits 3.1 seconds for the module to start.

### Methods

- `on(cmd_num, &block)` - Register a handler for a specific command number
- `on_unknown(&block)` - Register a handler for unknown commands
- `update` - Read what has arrived and run the handler of at most one command. Call it from your main loop
- `current_command_num` - The number of the last command, or `nil`
- `awake?` - `true` once the wakeup command (`0xFF`) has arrived
- `buffer_size` - The number of received bytes not used yet

For a complete list of preset voice recognition commands and their corresponding command numbers, refer to the [UNIT-ASR Command Reference](https://m5stack-doc.oss-cn-shenzhen.aliyuncs.com/635/UNIT-ASR-Command_EN.pdf).

## Complete Example

This example demonstrates voice command recognition using the M5Unit-ASR:

```ruby
require 'unitasr'
require 'uart'

UART_TX = 26
UART_RX = 32

asr = UnitASR.new(UART.new(unit: :ESP32_UART1, baudrate: 115200, txd_pin: UART_TX, rxd_pin: UART_RX))

asr.on(0x17) do
  puts "Command: pause"
end

asr.on(0x30) do
  puts "Command: ok"
end

asr.on(0x10) do
  puts "Command: open"
end

asr.on_unknown do |cmd|
  puts "Unknown command: 0x#{cmd.to_s(16)}"
end

loop do
  asr.update
  sleep_ms 50
end
```

## Development

The repository is a project of [`pico`](https://github.com/minishibakobo/picoruby-selfhost), which needs
the PicoRuby in `pico.yml`. The tests run on its VM, with a fake UART. They do not check a real module.

```console
picorake test   # or rake test
```

## License

MIT
