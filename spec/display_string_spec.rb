# frozen_string_literal: true

require 'spec_helper'
require 'appmap/event'

include AppMap

describe 'display_string' do
  def display_string(value)
    Event::MethodEvent.display_string value
  end

  def compare_display_string(value, expected)
    expect(display_string(value)).to eq(expected)
  end

  context 'for a' do
    it 'String' do
      compare_display_string 'foo', 'foo'
    end
    it 'long String' do
      compare_display_string 'foo' * 100, 'foo' * 33 + 'f (...200 more characters)'
    end
    it 'Array' do
      compare_display_string([ 1, 'my', :bar, [ 2, 3 ], { 4 => 5 } ], '[1, my, :bar, [2, 3], {4=>5}]')
    end
    it 'large Array' do
      compare_display_string 50.times.map { |i| i }, '[0, 1, 2, 3, 4, 5, 6, 7, 8, 9 (...40 more items)]'
    end
    it 'large Hash' do
      compare_display_string(50.times.map { |i| [ i*2, i*2+1] }.to_h, '{0=>1, 2=>3, 4=>5, 6=>7, 8=>9, 10=>11, 12=>13, 14=>15, 16=>17, 18=>19 (...40 more entries)}')
    end
    it 'Hash' do
      compare_display_string({ 1 => 2, 'my' => 'neighbor', bar: :baz, ary: [ 1, 2 ]}, '{1=>2, my=>neighbor, :bar=>:baz, :ary=>[1, 2]}')
    end
    it 'big Hash' do
      compare_display_string(50.times.map { |i| [ i*2, i*2+1] }.to_h, '{0=>1, 2=>3, 4=>5, 6=>7, 8=>9, 10=>11, 12=>13, 14=>15, 16=>17, 18=>19 (...40 more entries)}')
    end
    it 'File' do
      File.open(__FILE__) { |file| compare_display_string file, "File[path=#{__FILE__}]" }
    end
    it 'Net::HTTP' do
      require 'net/http'
      compare_display_string Net::HTTP.new('example.com', 8080), 'Net::HTTP[example.com:8080]'
    end
    it 'Net::HTTP request' do
      require 'net/http'
      compare_display_string Net::HTTP::Post.new('/users?id=1'), 'Net::HTTP::Post[POST /users?id=1]'
    end
  end

  context 'with a registered formatter' do
    let(:base) { Class.new { def to_s = 'to_s' } }
    let(:mod) { Module.new }

    before do
      stub_const('DisplayStringSpecBase', base)
      stub_const('DisplayStringSpecModule', mod)
      DisplayString.register('DisplayStringSpecBase') { |v| "base:#{v.class.name}" }
      DisplayString.register('DisplayStringSpecModule') { |v| "module:#{v.class.name}" }
    end

    after do
      DisplayString.instance_variable_get(:@formatters).delete('DisplayStringSpecBase')
      DisplayString.instance_variable_get(:@formatters).delete('DisplayStringSpecModule')
      DisplayString.send(:clear_cache)
    end

    it 'formats instances of the class' do
      compare_display_string base.new, 'base:DisplayStringSpecBase'
    end
    it 'formats instances of subclasses' do
      stub_const('DisplayStringSpecSub', Class.new(base))
      compare_display_string DisplayStringSpecSub.new, 'base:DisplayStringSpecSub'
    end
    it 'formats instances of anonymous subclasses' do
      compare_display_string Class.new(base).new, 'base:'
    end
    it 'formats instances of classes including the module' do
      stub_const('DisplayStringSpecIncluder', Class.new.tap { |c| c.include(mod) })
      compare_display_string DisplayStringSpecIncluder.new, 'module:DisplayStringSpecIncluder'
    end
    it 'prefers the nearest ancestor' do
      stub_const('DisplayStringSpecBoth', Class.new(base).tap { |c| c.include(mod) })
      compare_display_string DisplayStringSpecBoth.new, 'module:DisplayStringSpecBoth'
    end
    it 'does not keep classes alive, e.g. ones replaced by code reloading' do
      # Not stub_const, which keeps the classes until the example ends.
      10.times do
        Object.const_set(:DisplayStringSpecReloaded, Class.new(base))
        display_string(Object.const_get(:DisplayStringSpecReloaded).new)
        Object.send(:remove_const, :DisplayStringSpecReloaded)
      end
      5.times { GC.start(full_mark: true, immediate_sweep: true) }
      # The VM itself may keep the last class or so alive (Ruby 4.0 does, even
      # without AppMap); a leaking cache would keep all 10.
      expect(ObjectSpace.each_object(Class).count { |c| c.name == 'DisplayStringSpecReloaded' }).to be < 5
    end
    it 'falls back to #to_s without one' do
      compare_display_string Class.new { def to_s = 'plain' }.new, 'plain'
    end
  end
end
