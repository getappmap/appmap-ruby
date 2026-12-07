require 'appmap/handler/function_handler'
require 'appmap/open_ssl_info'

module AppMap
  module Handler
    # Labels OpenSSL calls with the algorithms they use, e.g.
    # crypto.algorithm.AES-256-GCM for a cipher, or crypto.algorithm.EC,
    # crypto.curve.prime256v1 and crypto.algorithm.SHA256 for signing with an
    # EC key. These describe the call, not the function (the same PKey#sign
    # signs with RSA in one call and EC in the next), so they go on the call
    # event, not in the class map.
    class OpenSSLHandler < FunctionHandler
      def handle_call(receiver, args)
        super.tap do |event|
          labels = algorithm_labels(receiver, args)
          next if labels.empty?

          event.labels = ((event.labels || []) + labels).uniq
        end
      end

      protected

      def algorithm_labels(receiver, args)
        case receiver
        when ::OpenSSL::Cipher
          [ label('algorithm', receiver.name) ]
        when ::OpenSSL::PKey::PKey
          # sign(digest, data), verify(digest, signature, data) and variants
          key_labels(receiver) + (signature_method? ? digest_labels(args[0]) : [])
        else
          # X509 certificates, requests and CRLs: sign(key, digest), verify(key)
          key_labels(args[0]) + digest_labels(args[1])
        end
      rescue StandardError
        # The call itself is still recorded; the arguments may well be invalid,
        # in which case it's about to fail anyway.
        []
      end

      def signature_method?
        hook_method.name.to_s.start_with?('sign', 'verify')
      end

      def key_labels(key)
        info = OpenSSLInfo.key_info(key) || {}
        [
          (label('algorithm', info[:algorithm]) if info[:algorithm]),
          (label('curve', info[:curve]) if info[:curve]),
          (label('key_size', info[:key_size]) if info[:key_size])
        ].compact
      end

      # Ed25519 and Ed448 keys sign with a nil digest, which gets no label.
      def digest_labels(digest)
        name = OpenSSLInfo.digest_name(digest)
        name ? [ label('algorithm', name) ] : []
      end

      def label(kind, value)
        [ 'crypto', kind, value ].join('.')
      end
    end
  end
end
