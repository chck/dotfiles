# Check literal mitamae includes on both platforms without provisioning a host.
Dir.chdir(File.expand_path('..', __dir__)) do
  errors = []
  Dir['{roles,cookbooks}/*/default.rb'].each do |path|
    File.foreach(path).with_index(1) do |line, number|
      match = line.match(/^\s*include_(role|cookbook)\s*\(?\s*['"]([^'"]+)['"]/)
      next unless match

      target = "#{match[1]}s/#{match[2]}/default.rb"
      errors << "#{path}:#{number}: restore #{target} or correct the include" unless File.file?(target)
    end
  end
  abort errors.join("\n") unless errors.empty?
end
