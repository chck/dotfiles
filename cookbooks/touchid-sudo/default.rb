# Let Touch ID answer sudo prompts. /etc/pam.d/sudo_local is read by sudo and,
# unlike /etc/pam.d/sudo, survives macOS updates. The template shipped by macOS
# carries the pam_tid line commented out, so enabling it is uncommenting it.
# The guard is on the active line, so a hand-edited sudo_local is left alone.
case node[:platform]
when 'darwin'
  execute %q(sed 's/^#auth/auth/' /etc/pam.d/sudo_local.template | sudo tee /etc/pam.d/sudo_local > /dev/null) do
    not_if %q(grep -qs '^auth.*pam_tid.so' /etc/pam.d/sudo_local)
  end
else
  raise NotImplementedError
end
