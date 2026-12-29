include_cookbook 'rust'

execute "cargo install monolith" do
  not_if "which monolith"
end
