# frozen_string_literal: true

AppMap::DisplayString.register('File') { |file| "#{file.class}[path=#{file.path}]" }
