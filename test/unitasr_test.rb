require "unitasr"

class FakeUART
  attr_reader :clears

  def initialize
    @rx = []
    @clears = 0
  end

  def receive(*bytes)
    @rx += bytes
  end

  def bytes_available
    @rx.size
  end

  def read(length)
    @rx.shift(length).pack("C*")
  end

  def clear_rx_buffer
    @clears += 1
    @rx = []
  end
end

module UnitASRHelper
  def setup
    $slept_ms = []
    @uart = FakeUART.new
    @asr = UnitASR.new(@uart)
    @calls = []
  end

  def packet(cmd)
    [0xAA, 0x55, cmd, 0x55, 0xAA]
  end

  def receive(*bytes)
    @uart.receive(*bytes)
    @asr.update
  end
end

class UnitASR
  def sleep_ms(ms)
    $slept_ms << ms
  end
end

class UnitASRInitTest < Picotest::Test
  include UnitASRHelper

  def test_waits_for_the_module_to_start_and_drops_what_it_sent
    assert_equal 3100, $slept_ms.sum
    assert_equal 1, @uart.clears
  end

  def test_starts_without_a_command
    assert_nil @asr.current_command_num
    assert_equal false, @asr.awake?
    assert_equal 0, @asr.buffer_size
  end

  def test_works_with_a_uart_that_cannot_clear
    uart = Object.new
    def uart.bytes_available = 0
    assert_equal 0, UnitASR.new(uart).buffer_size
  end
end

class UnitASRCommandTest < Picotest::Test
  include UnitASRHelper

  def test_a_packet_calls_the_handler_of_its_command
    @asr.on(0x17) { @calls << :pause }
    @asr.on(0x30) { @calls << :ok }
    receive(*packet(0x30))
    assert_equal [:ok], @calls
    assert_equal 0x30, @asr.current_command_num
    assert_equal 0, @asr.buffer_size
  end

  def test_on_replaces_the_handler_of_the_same_command
    @asr.on(0x17) { @calls << :first }
    @asr.on(0x17) { @calls << :second }
    receive(*packet(0x17))
    assert_equal [:second], @calls
  end

  def test_a_command_without_a_handler_goes_to_on_unknown_with_its_number
    @asr.on(0x17) { @calls << :pause }
    @asr.on_unknown { |cmd| @calls << cmd }
    receive(*packet(0x42))
    assert_equal [0x42], @calls
    assert_equal 0x42, @asr.current_command_num
  end

  def test_a_command_without_any_handler_is_only_remembered
    receive(*packet(0x42))
    assert_equal 0x42, @asr.current_command_num
  end

  def test_only_the_wakeup_command_makes_it_awake
    receive(*packet(0x17))
    assert_equal false, @asr.awake?
    @asr.on(0xFF) { @calls << :wakeup }
    receive(*packet(0xFF))
    assert_equal true, @asr.awake?
    assert_equal [:wakeup], @calls
  end

  def test_update_without_data_does_nothing
    @asr.on_unknown { |cmd| @calls << cmd }
    @asr.update
    assert_equal [], @calls
    assert_nil @asr.current_command_num
  end
end

class UnitASRPacketTest < Picotest::Test
  include UnitASRHelper

  def setup
    super
    @asr.on_unknown { |cmd| @calls << cmd }
  end

  def test_a_packet_split_over_updates_is_joined
    receive(0xAA, 0x55, 0x17)
    assert_equal [], @calls
    assert_equal 3, @asr.buffer_size
    receive(0x55, 0xAA)
    assert_equal [0x17], @calls
  end

  def test_bytes_before_a_packet_are_dropped_with_it
    receive(0x01, 0xAA, *packet(0x17), 0x02)
    assert_equal [0x17], @calls
    assert_equal 1, @asr.buffer_size
  end

  def test_one_update_handles_one_packet
    receive(*packet(0x17), *packet(0x30))
    assert_equal [0x17], @calls
    assert_equal 5, @asr.buffer_size
    @asr.update
    assert_equal [0x17, 0x30], @calls
  end

  def test_a_packet_with_a_wrong_header_or_footer_is_not_a_command
    receive(0xAA, 0x54, 0x17, 0x55, 0xAA)
    receive(0xAA, 0x55, 0x17, 0x55, 0xAB)
    assert_equal [], @calls
    assert_equal 10, @asr.buffer_size
  end

  def test_noise_longer_than_10_bytes_loses_its_5_oldest
    receive(*([0x00] * 11))
    assert_equal 6, @asr.buffer_size
  end

  def test_the_buffer_keeps_the_newest_20_bytes
    receive(*packet(0x17), *([0x00] * 20))
    assert_equal [], @calls
    assert_equal 15, @asr.buffer_size
  end

  def test_bytes_over_0x7F_are_read_as_one_byte_each
    receive(*packet(0xE3))
    assert_equal [0xE3], @calls
  end
end
