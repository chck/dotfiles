execute 'curl -sSf https://radicle.dev/install | sh' do
  not_if 'which rad'
end
