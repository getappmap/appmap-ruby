# frozen_string_literal: true

require_relative '../open_ssl_info'

# OpenSSL::PKey::RSA#to_s and DSA#to_s export the private key as PEM.
AppMap::DisplayString.register('OpenSSL::PKey::PKey') do |key|
  info = AppMap::OpenSSLInfo.key_info(key)
  details = [
    # Subclasses such as RSA already name the algorithm.
    (info[:algorithm] if key.instance_of?(OpenSSL::PKey::PKey)),
    info[:curve],
    ("#{info[:key_size]} bits" if info[:key_size]),
    AppMap::OpenSSLInfo.key_fingerprint(key)
  ].compact
  details.empty? ? key.class.name : "#{key.class.name}[#{details.join(', ')}]"
end

# The #to_s of digests and HMACs is the hash of the data fed in so far; for one
# passed to e.g. PKey#sign that's the hash of nothing, which says nothing. Show
# the algorithm, and keep a prefix of the hash for comparing values.
AppMap::DisplayString.register('OpenSSL::Digest') do |digest|
  "#{digest.class.name}[#{digest.name}, #{digest.hexdigest[0, 8]}...]"
end
AppMap::DisplayString.register('OpenSSL::HMAC') { |hmac| "#{hmac.class.name}[#{hmac.hexdigest[0, 8]}...]" }

AppMap::DisplayString.register('OpenSSL::Cipher') { |cipher| "#{cipher.class.name}[#{cipher.name}]" }
