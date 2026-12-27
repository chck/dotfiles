include_cookbook 'raycast'

case node[:platform]
when 'darwin'
  hotkeys = 'com.apple.symbolichotkeys'

  # 64: Spotlight search -> off (Raycast takes over).
  # 60: previous input source -> Command+Space (key 49 = Space, 1048576 = Command).
  # Both are plain `defaults write`s, so re-applying changes nothing.
  execute 'disable Spotlight search shortcut' do
    command "defaults write #{hotkeys} AppleSymbolicHotKeys -dict-add 64 " \
            "'<dict><key>enabled</key><false/><key>value</key><dict><key>parameters</key>" \
            "<array><integer>65535</integer><integer>49</integer><integer>1048576</integer></array>" \
            "<key>type</key><string>standard</string></dict></dict>'"
  end

  execute 'switch input source with Command+Space' do
    command "defaults write #{hotkeys} AppleSymbolicHotKeys -dict-add 60 " \
            "'<dict><key>enabled</key><true/><key>value</key><dict><key>parameters</key>" \
            "<array><integer>32</integer><integer>49</integer><integer>1048576</integer></array>" \
            "<key>type</key><string>standard</string></dict></dict>'"
  end

  # The Raycast hotkey (Control+Space) is set in Raycast > Settings > General;
  # no `defaults` key for it was found, so it is not managed here.
else
  raise NotImplementedError
end
