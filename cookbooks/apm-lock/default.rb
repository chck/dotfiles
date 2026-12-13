# `apm-lock` updates the apm skills and copies the resulting lock back into
# config/apm/apm.lock.yaml. In ~/bin as a script for the same reason as `up`.
# It reads the ~/.apm/apm.yml symlink that cookbooks/claude creates, so this
# recipe pulls that in rather than relying on the order of the darwin role.
include_cookbook 'claude'

dotfile 'apm-lock' do
  source 'bin/apm-lock'
  destination "#{ENV['HOME']}/bin"
end
