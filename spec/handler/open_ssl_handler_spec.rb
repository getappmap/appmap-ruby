# frozen_string_literal: true

require 'spec_helper'
require 'appmap/config'
require 'openssl'

describe 'AppMap::Handler::OpenSSLHandler' do
  include_context 'collect events'
  let!(:config) { AppMap::Config.new('hook_spec') }
  before { AppMap.configuration = config }
  after { AppMap.configuration = nil }

  def record_block
    AppMap::Hook.new(config).enable do
      tracer = AppMap.tracing.trace
      AppMap::Event.reset_id_counter
      begin
        yield
      ensure
        AppMap.tracing.delete(tracer)
      end
      tracer
    end
  end

  def receiver_labels(&block)
    events = collect_events(record_block(&block))
    events.find { |e| e[:event] == :call }[:receiver][:labels]
  end

  let(:ec_key) { OpenSSL::PKey::EC.generate('prime256v1') }
  let(:rsa_key) { OpenSSL::PKey::RSA.new(2048) }

  it 'labels signing with the key type, curve and digest' do
    expect(receiver_labels { ec_key.sign(OpenSSL::Digest.new('SHA256'), 'data') })
      .to eq(%w[crypto.algorithm.EC crypto.curve.prime256v1 crypto.algorithm.SHA256])
  end

  it 'labels signing with the key size, and normalizes digest names' do
    expect(receiver_labels { rsa_key.sign('sha384', 'data') })
      .to eq(%w[crypto.algorithm.RSA crypto.key_size.2048 crypto.algorithm.SHA384])
  end

  it 'labels signing without a digest' do
    skip 'needs openssl gem >= 3.0' unless OpenSSL::PKey.respond_to?(:generate_key)
    key = OpenSSL::PKey.generate_key('ED25519')
    expect(receiver_labels { key.sign(nil, 'data') }).to eq(%w[crypto.algorithm.ED25519])
  end

  it 'labels X509 signing with the signing key and digest' do
    cert = OpenSSL::X509::Certificate.new
    cert.version = 2
    cert.serial = 1
    cert.subject = cert.issuer = OpenSSL::X509::Name.parse('/CN=test')
    cert.public_key = ec_key
    cert.not_before = Time.now
    cert.not_after = Time.now + 60
    labels = receiver_labels { cert.sign(ec_key, OpenSSL::Digest.new('SHA512')) }
    expect(labels).to eq(%w[crypto.algorithm.EC crypto.curve.prime256v1 crypto.algorithm.SHA512])
  end

  it 'labels X509 verification with the key' do
    request = OpenSSL::X509::Request.new
    request.version = 0
    request.subject = OpenSSL::X509::Name.parse('/CN=test')
    request.public_key = rsa_key
    request.sign(rsa_key, 'SHA256')
    expect(receiver_labels { request.verify(rsa_key) }).to eq(%w[crypto.algorithm.RSA crypto.key_size.2048])
  end

  context 'records and labels' do
    let!(:signature) { ec_key.sign('SHA256', 'data') }
    let(:ec_labels) { %w[crypto.algorithm.EC crypto.curve.prime256v1] }

    def self.needs_openssl3
      before { skip 'needs openssl gem >= 3.0' unless OpenSSL::PKey::PKey.method_defined?(:sign_raw) }
    end

    def calls(&block)
      collect_events(record_block(&block)).select { |e| e[:event] == :call }.map do |e|
        [ e[:method_id], e[:receiver][:labels] ]
      end
    end

    it 'PKey#verify' do
      expect(calls { ec_key.verify('SHA256', signature, 'data') })
        .to eq([ [ 'verify', ec_labels + %w[crypto.algorithm.SHA256] ] ])
    end

    it 'RSA#sign_pss and #verify_pss' do
      rsa_labels = %w[crypto.algorithm.RSA crypto.key_size.2048 crypto.algorithm.SHA256]
      expect(calls do
        sig = rsa_key.sign_pss('SHA256', 'data', salt_length: :digest, mgf1_hash: 'SHA256')
        rsa_key.verify_pss('SHA256', sig, 'data', salt_length: :auto, mgf1_hash: 'SHA256')
      end).to eq([ [ 'sign_pss', rsa_labels ], [ 'verify_pss', rsa_labels ] ])
    end

    describe 'with openssl gem >= 3.0' do
      needs_openssl3

      it 'PKey#sign_raw and #verify_raw' do
        hash = OpenSSL::Digest.digest('SHA256', 'data')
        labels = ec_labels + %w[crypto.algorithm.SHA256]
        expect(calls do
          sig = ec_key.sign_raw('SHA256', hash)
          ec_key.verify_raw('SHA256', sig, hash)
        end).to eq([ [ 'sign_raw', labels ], [ 'verify_raw', labels ] ])
      end

      it 'PKey#verify_recover' do
        sig = rsa_key.sign_raw(nil, 'data')
        expect(calls { rsa_key.verify_recover(nil, sig) })
          .to eq([ [ 'verify_recover', %w[crypto.algorithm.RSA crypto.key_size.2048] ] ])
      end

      it 'PKey#encrypt and #decrypt, without taking the data for a digest' do
        rsa_labels = %w[crypto.algorithm.RSA crypto.key_size.2048]
        expect(calls do
          ciphertext = rsa_key.encrypt('SHA256')
          rsa_key.decrypt(ciphertext)
        end).to eq([ [ 'encrypt', rsa_labels ], [ 'decrypt', rsa_labels ] ])
      end

      it 'PKey#derive' do
        peer = OpenSSL::PKey::EC.generate('prime256v1')
        expect(calls { ec_key.derive(peer) }).to eq([ [ 'derive', ec_labels ] ])
      end

      it 'legacy methods implemented with them' do
        hash = OpenSSL::Digest.digest('SHA256', 'data')
        expect(calls { ec_key.dsa_sign_asn1(hash) }).to eq([ [ 'sign_raw', ec_labels ] ])
      end
    end

    it 'X509::Certificate#verify' do
      cert = OpenSSL::X509::Certificate.new
      cert.version = 2
      cert.serial = 1
      cert.subject = cert.issuer = OpenSSL::X509::Name.parse('/CN=test')
      cert.public_key = ec_key
      cert.not_before = Time.now
      cert.not_after = Time.now + 60
      cert.sign(ec_key, 'SHA256')
      expect(calls { cert.verify(ec_key) }).to eq([ [ 'verify', ec_labels ] ])
    end

    it 'X509::CRL#sign and #verify' do
      crl = OpenSSL::X509::CRL.new
      crl.version = 1
      crl.issuer = OpenSSL::X509::Name.parse('/CN=test')
      crl.last_update = Time.now
      crl.next_update = Time.now + 60
      expect(calls do
        crl.sign(ec_key, 'SHA384')
        crl.verify(ec_key)
      end).to eq([ [ 'sign', ec_labels + %w[crypto.algorithm.SHA384] ], [ 'verify', ec_labels ] ])
    end
  end

  it 'labels ciphers with their algorithm' do
    # Not GCM: OpenSSL 1.1 (used by Ruby 3.0) names it id-aes256-GCM.
    cipher = OpenSSL::Cipher.new('aes-256-cbc')
    expect(receiver_labels { cipher.encrypt }).to eq(%w[crypto.algorithm.AES-256-CBC])
  end

  it 'does not label an unknown digest' do
    labels = receiver_labels do
      ec_key.sign('no-such-digest', 'data')
    rescue StandardError
      nil
    end
    expect(labels).to eq(%w[crypto.algorithm.EC crypto.curve.prime256v1])
  end

  it 'still records the call if working out the labels fails' do
    allow(AppMap::OpenSSLInfo).to receive(:key_info).and_raise('oops')
    events = collect_events(record_block { ec_key.sign('SHA256', 'data') })
    expect(events.map { |e| e[:event] }).to eq(%i[call return])
    expect(events[0][:receiver]).not_to have_key(:labels)
  end
end
