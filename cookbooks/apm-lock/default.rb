# `apm-lock` updates the apm skills and copies the resulting lock back into
# config/apm/apm.lock.yaml. In ~/bin as a script for the same reason as `up`.
dotfile 'apm-lock' do
  source 'bin/apm-lock'
  destination "#{ENV['HOME']}/bin"
end
