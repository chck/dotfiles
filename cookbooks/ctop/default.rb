version = "0.7.7"
url_prefix = "https://github.com/bcicen/ctop/releases/download/v#{version}/ctop-#{version}"

case node[:platform]
when 'darwin'
  # Not github_binary: /usr/local/bin is root-owned on Apple Silicon, so its
  # sudo-less mv fails, and the release only ships a darwin-amd64 binary.
  execute 'brew install ctop' do
    not_if 'which ctop'
  end
when 'ubuntu'
  github_binary 'ctop' do
    raw_url "#{url_prefix}-linux-amd64"
  end
when 'redhat'
  github_binary 'ctop' do
    raw_url "#{url_prefix}-linux-arm64"
  end
else
  raise NotImplementedError
end
