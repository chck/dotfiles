case node[:platform]
when 'darwin'
  execute 'brew install --cask karabiner-elements' do
    not_if 'test -d /Applications/karabiner-elements.app/'
  end
  # Karabiner creates a real ~/.config/karabiner on first launch. `link` would
  # then nest the symlink inside it and the tracked karabiner.json never loads,
  # so move a real directory aside first.
  execute 'move aside existing ~/.config/karabiner directory' do
    command 'mv "$HOME/.config/karabiner" "$HOME/.config/karabiner.bak-$(date +%Y%m%d%H%M%S)"'
    only_if 'test -d "$HOME/.config/karabiner" && ! test -L "$HOME/.config/karabiner"'
  end
  dotfile "karabiner" do
    destination "#{ENV['HOME']}/.config"
  end
else
  raise NotImplementedError
end
