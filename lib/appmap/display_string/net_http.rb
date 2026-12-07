# frozen_string_literal: true

AppMap::DisplayString.register('Net::HTTP') { |http| "#{http.class}[#{http.address}:#{http.port}]" }
AppMap::DisplayString.register('Net::HTTPGenericRequest') { |request| "#{request.class}[#{request.method} #{request.path}]" }
