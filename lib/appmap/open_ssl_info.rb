# frozen_string_literal: true

module AppMap
  # Describes OpenSSL objects by their algorithm and parameters, without
  # exposing key material.
  module OpenSSLInfo
    module_function

    # @return [Hash, nil] :algorithm, plus :curve or :key_size where they apply;
    #   nil if key is not an OpenSSL::PKey::PKey.
    def key_info(key)
      return unless defined?(::OpenSSL::PKey::PKey) && key.is_a?(::OpenSSL::PKey::PKey)

      case key
      when ::OpenSSL::PKey::RSA then { algorithm: 'RSA', key_size: key.n&.num_bits }
      when ::OpenSSL::PKey::DSA then { algorithm: 'DSA', key_size: key.p&.num_bits }
      when ::OpenSSL::PKey::DH then { algorithm: 'DH', key_size: key.p&.num_bits }
      when ::OpenSSL::PKey::EC then { algorithm: 'EC', curve: key.group&.curve_name }
      else { algorithm: (key.oid if key.respond_to?(:oid)) }
      end.compact
    end

    # @return [String, nil] the canonical OpenSSL name of a digest given as an
    #   OpenSSL::Digest or by name, e.g. "SHA256" for "sha256"; nil for
    #   anything else, including names OpenSSL doesn't know.
    def digest_name(digest)
      case digest
      when ::OpenSSL::Digest
        digest.name
      when String, Symbol
        begin
          ::OpenSSL::Digest.new(digest.to_s).name
        rescue StandardError
          nil
        end
      end
    end

    # The SHA-256 of the key's DER-encoded SubjectPublicKeyInfo, the same value
    # used for public key pinning. It identifies a key across recordings without
    # revealing anything about the private key, and can be reproduced with
    # `openssl pkey -pubout -outform der | openssl dgst -sha256 -binary | base64`.
    #
    # @return [String, nil] e.g. "SHA256:47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU",
    #   or nil if the key can't be exported (e.g. on openssl gem < 3.0).
    def key_fingerprint(key)
      return unless key.respond_to?(:public_to_der)

      # pack('m0') is strict Base64; the base64 gem isn't a default gem since Ruby 3.4.
      "SHA256:#{[ ::OpenSSL::Digest.digest('SHA256', key.public_to_der) ].pack('m0').delete('=')}"
    rescue StandardError
      nil
    end
  end
end
