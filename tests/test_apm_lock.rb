require 'tmpdir'

# Capture only the migration command and its guard from the real recipe.
def node
  { platform: 'darwin' }
end

def dotfiles_root
  File.expand_path('..', __dir__)
end

def include_cookbook(name); end
def dotfile(name); end
def link(path); end

def execute(name)
  return unless name == 'migrate personal skills in the APM lock'

  yield
  throw :captured
end

def command(value)
  @migration = value
end

def only_if(value)
  @guard = value
end

Dir.mktmpdir do |home|
  ENV['HOME'] = home
  catch(:captured) { load File.join(dotfiles_root, 'cookbooks/claude/default.rb') }
  Dir.mkdir("#{home}/.apm")
  lock = "#{home}/.apm/apm.lock.yaml"
  expected = File.read(File.join(dotfiles_root, 'config/apm/apm.lock.yaml'))
  old = '~/Works/github.com/chck/dotfiles/config/.claude/plugins/chck/plugins/personal-skills'
  File.write(lock, expected.gsub('~/.apm/personal-skills', old))
  raise 'Skipped legacy lock' unless system(@guard)
  raise 'Migration failed' unless system(@migration)
  raise 'Unexpected lock contents' unless File.read(lock) == expected
  raise 'Repeated migration' if system(@guard)
end

Dir.mktmpdir do |home|
  ENV['HOME'] = home
  Dir.mkdir("#{home}/.apm")
  path = "#{home}/.apm/personal-skills"
  Dir.mkdir(path)
  begin
    catch(:captured) { load File.join(dotfiles_root, 'cookbooks/claude/default.rb') }
  rescue RuntimeError => error
    raise unless error.message.include?("Cannot link #{path}")
  else
    raise 'Accepted a conflicting directory'
  end
  raise 'Removed existing directory' unless File.directory?(path)
end
