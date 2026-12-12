case node[:platform]
when 'darwin'
  execute 'brew install sqruff' do
    not_if "which sqruff"
  end
else
  raise NotImplementedError
end
