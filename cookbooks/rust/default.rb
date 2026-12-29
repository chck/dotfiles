execute 'installer=$(curl -fsSL https://sh.rustup.rs) && sh -c "$installer" -- -y --no-modify-path && test -x ~/.cargo/bin/rustc' do
  not_if 'test -x ~/.cargo/bin/rustup && test -x ~/.cargo/bin/rustc'
end

unless ENV['PATH'].include?("#{ENV['HOME']}/.cargo/bin:")
  MItamae.logger.info('Prepending ~/.cargo/bin to PATH during this execution')
  ENV['PATH'] = "#{ENV['HOME']}/.cargo/bin:#{ENV['PATH']}"
end

# Migrate the old Cargo package and restore any missing rustup proxies below.
execute 'cargo uninstall rustfmt' do
  only_if 'cargo install --list | grep -q "^rustfmt v"'
end

%w[rust-src rustfmt].each do |component|
  execute "rustup component add #{component}" do
    not_if "rustup component list --installed | grep -Eq '^#{component}(-|$)'"
  end
end

%w[rustfmt cargo-fmt].each do |proxy|
  execute "ln -s rustup ~/.cargo/bin/#{proxy}" do
    not_if "test -e ~/.cargo/bin/#{proxy}"
  end
end

package 'cmake'
case node[:platform]
when 'darwin'
  execute 'brew install openssl' do
    not_if 'test -d /opt/homebrew/opt/openssl/'
  end
  cargo 'cargo-edit'
when 'ubuntu'
  execute 'sudo apt install -y pkg-config libssl-dev' do
    not_if "dpkg -l | grep '^ii' | grep pkg-config"
    not_if "dpkg -l | grep '^ii' | grep libssl-dev"
  end
  cargo 'cargo-edit'
  cargo 'bat'
  cargo 'du-dust'
  cargo 'bottom'
end
cargo 'rust-script'
execute '''cat <<EOF >> ~/.zsh/lib/aliases.zsh
# rust-script
alias rust="rust-script"
EOF
''' do
  not_if 'grep rust-script ~/.zsh/lib/aliases.zsh'
end
execute 'cargo install --locked --force cargo-nextest' do
  not_if 'cargo install --list | grep "^cargo-nextest"'
end
cargo 'cargo-update'
cargo 'cargo-binstall'
cargo 'cargo-deps'
cargo 'cargo-benchcmp'
cargo 'cargo-expand'
cargo 'cargo-make'
cargo 'cargo-machete'
cargo 'cargo-features-manager'
cargo 'cargo-generate'
cargo 'cargo-wizard'
cargo 'hexyl'
cargo 'jless'
cargo 'hyperfine'
cargo 'wasm-pack'
cargo 'git-delta'
cargo 'rust-stakeholder' do
  git_url "https://github.com/giacomo-b/rust-stakeholder.git"
end
execute '''cat <<EOF >> ~/.zsh/lib/aliases.zsh
# rust-stakeholder
alias sl="rust-stakeholder --dev-type data-science --jargon high"
EOF
''' do
  not_if 'grep rust-stakeholder ~/.zsh/lib/aliases.zsh'
end
