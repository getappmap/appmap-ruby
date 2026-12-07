# frozen_string_literal: true

# The #to_s of a digest is the full hash of the data fed in so far. Keep a
# prefix for comparing values; see display_string/openssl.rb.
AppMap::DisplayString.register('Digest::Instance') { |digest| "#{digest.class.name}[#{digest.hexdigest[0, 8]}...]" }
