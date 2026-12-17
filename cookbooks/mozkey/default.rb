case node[:platform]
when 'darwin'
  # Unofficial tap; the cask runs an unsigned pkg that installs /Library/Input Methods/Mozc.app.
  # Log out and back in afterwards, then add "ひらがな（Mozkey）" in System Settings > Keyboard.
  execute 'brew tap miz77/mozkey' do
    not_if 'brew tap | grep -q miz77/mozkey'
  end

  execute 'brew install --cask miz77/mozkey/mozkey' do
    not_if 'brew list --cask mozkey'
  end
else
  raise NotImplementedError
end
