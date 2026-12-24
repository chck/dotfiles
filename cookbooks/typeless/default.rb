case node[:platform]
when 'darwin'
  execute 'brew install --cask typeless' do
    not_if 'test -d /Applications/Typeless.app'
  end
else
  raise NotImplementedError
end
