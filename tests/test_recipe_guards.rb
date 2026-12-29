# Run with ruby tests/test_recipe_guards.rb. Exercise the shell guards in a temporary
# home without installing a toolchain or touching the checkout's Git hooks.
require 'tmpdir'

root = File.expand_path('..', __dir__)
recipes = Dir[File.join(root, 'cookbooks/*/default.rb')]
recipes.each do |file|
  next if file.end_with?('/rust/default.rb')
  source = File.read(file)
  next unless source.match?(/^\s*execute ['"]cargo install /)
  raise "Missing Rust dependency in #{file}" unless source.include?("include_cookbook 'rust'")
end

# Collect execute resources up to the first unrelated package.
def execute(command)
  @guards[command] = yield
end

def not_if(condition)
  "! ( #{condition} )"
end

def only_if(condition)
  condition
end

def include_cookbook(name)
  raise "Unexpected dependency #{name}" unless name == 'mise'
end

def package(name)
  throw :stop if name == 'cmake'
end

Dir.mktmpdir do |home|
  Dir.chdir(home) do
    ENV['HOME'] = home
    ENV['CARGO_HOME'] = "#{home}/.cargo"
    ENV['PATH'] = "#{home}/.cargo/bin:/usr/bin:/bin"
    @guards = {}
    catch(:stop) { load File.join(root, 'cookbooks/rust/default.rb') }
    load File.join(root, 'cookbooks/pre-commit/default.rb')
    hooks = @guards.delete('mise exec -- pre-commit install')
    system('git init -q') or raise 'git init failed'
    %w[commit-msg pre-commit].each do |hook|
      system(hooks) or raise "Missing #{hook} did not trigger installation"
      system("touch .git/hooks/#{hook} && chmod +x .git/hooks/#{hook}") or raise hook
    end
    raise 'Reinstalled both hooks' if system(hooks)

    system('mkdir -p .cargo/bin') or raise 'mkdir failed'
    File.write('.cargo/bin/curl', "#!/bin/sh\nexit 22\n")
    File.chmod(0755, '.cargo/bin/curl')
    installer, guard = @guards.first
    system(guard) or raise 'Skipped missing Rust'
    raise 'Ignored download failure' if system(installer)

    File.write('.cargo/bin/rustup', <<~SH)
      #!/bin/sh
      case "$*" in
        "component list --installed") printf 'rust-src\\nrustfmt-test-target\\n' ;;
        *) exit 1 ;;
      esac
    SH
    File.write('.cargo/bin/cargo', <<~SH)
      #!/bin/sh
      case "$*" in
        "install --list") test ! -f legacy || echo 'rustfmt v0.10.0:' ;;
        "uninstall rustfmt") rm legacy .cargo/bin/rustfmt .cargo/bin/cargo-fmt ;;
        *) exit 1 ;;
      esac
    SH
    File.chmod(0755, '.cargo/bin/rustup', '.cargo/bin/cargo')
    File.symlink('rustup', '.cargo/bin/rustc')
    system('touch legacy .cargo/bin/rustfmt .cargo/bin/cargo-fmt') or raise 'fixture failed'
    @guards.each do |command, condition|
      next unless system(condition)
      system(command) or raise command
    end
    %w[rustfmt cargo-fmt].each do |proxy|
      raise proxy unless File.identical?(".cargo/bin/#{proxy}", '.cargo/bin/rustup')
    end
    @guards.each do |command, condition|
      raise "Repeated #{command}" if system(condition)
    end
  end
end
