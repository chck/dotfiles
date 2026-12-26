case node[:platform]
when 'darwin'
  execute 'brew install --cask geekbench' do
    not_if 'brew list --cask geekbench'
  end
else
  raise NotImplementedError
end
