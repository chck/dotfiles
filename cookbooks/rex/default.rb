case node[:platform]
when 'darwin'
  # The cask is `rex-app`. A bare `rex` is Rexify, an unrelated remote-command
  # formula, so never shorten this name. The cask needs macOS 15 or later.
  execute 'brew install --cask rex-app' do
    not_if 'test -d /Applications/Rex.app'
  end
else
  raise NotImplementedError
end
