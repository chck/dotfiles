case node[:platform]
when 'darwin'
  execute 'brew install mole' do
    not_if 'which mo'
  end
else
  raise NotImplementedError
end
