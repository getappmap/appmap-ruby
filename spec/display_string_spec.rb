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
    it 'shows the class name, not #to_s, if the formatter fails' do
      DisplayString.register('DisplayStringSpecBase') { |_| raise 'oops' }
      compare_display_string base.new, 'DisplayStringSpecBase'
    end
  end

  context 'for cryptographic objects' do
    require 'openssl'
    require 'digest'

    # Key fingerprints need PKey#public_to_der, from openssl gem 3.0 (Ruby 3.1).
    fingerprint = OpenSSL::PKey::PKey.method_defined?(:public_to_der) ? /, SHA256:[A-Za-z0-9+\/]{43}/ : //

    it 'RSA key shows the key size, not the private key' do
      key = OpenSSL::PKey::RSA.new(2048)
      expect(display_string(key)).to match(/\AOpenSSL::PKey::RSA\[2048 bits#{fingerprint}\]\z/)
    end
    it 'EC key shows the curve' do
      key = OpenSSL::PKey::EC.generate('prime256v1')
      expect(display_string(key)).to match(/\AOpenSSL::PKey::EC\[prime256v1#{fingerprint}\]\z/)
    end
    it 'generic key shows the algorithm' do
      skip 'needs openssl gem >= 3.0' unless OpenSSL::PKey.respond_to?(:generate_key)
      key = OpenSSL::PKey.generate_key('ED25519')
      expect(display_string(key)).to match(/\AOpenSSL::PKey::PKey\[ED25519#{fingerprint}\]\z/)
    end
    it 'key fingerprint is the SHA-256 of the public key, so it matches for the public half' do
      skip 'needs openssl gem >= 3.0' unless OpenSSL::PKey::PKey.method_defined?(:public_to_der)
      key = OpenSSL::PKey::EC.generate('prime256v1')
      public_key = OpenSSL::PKey.read(key.public_to_pem)
      expect(display_string(public_key)).to eq(display_string(key))
      expect(display_string(key)).to include([ Digest::SHA256.digest(key.public_to_der) ].pack('m0').delete('='))
    end
    it 'OpenSSL::Digest shows the algorithm and a prefix of the hash' do
      compare_display_string OpenSSL::Digest.new('sha256'), 'OpenSSL::Digest[SHA256, e3b0c442...]'
      compare_display_string OpenSSL::Digest.new('sha256').update('secret'), 'OpenSSL::Digest[SHA256, 2bb80d53...]'
    end
    it 'OpenSSL::HMAC shows a prefix of the MAC' do
      compare_display_string OpenSSL::HMAC.new('key', 'SHA256'), 'OpenSSL::HMAC[5d5d1395...]'
    end
    it 'Digest shows a prefix of the hash' do
      compare_display_string Digest::SHA256.new.update('secret'), 'Digest::SHA256[2bb80d53...]'
    end
    it 'OpenSSL::Cipher shows the algorithm' do
      # Not GCM: OpenSSL 1.1 (used by Ruby 3.0) names it id-aes256-GCM.
      compare_display_string OpenSSL::Cipher.new('aes-256-cbc'), 'OpenSSL::Cipher[AES-256-CBC]'
    end
  end
end
