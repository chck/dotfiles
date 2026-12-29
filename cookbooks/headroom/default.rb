case node[:platform]
when 'darwin'
  include_cookbook 'mise'
  include_cookbook 'ax'
  include_cookbook 'jq'
  dotfile 'Library/LaunchAgents/local.headroom.proxy.plist' do
    source 'headroom/local.headroom.proxy.plist'
  end
  sync_agent = %(sh "#{dotfiles_root}/cookbooks/headroom/sync-agent.sh")
  execute sync_agent do
    not_if "#{sync_agent} --check"
  end
  dotfile 'with-headroom' do
    source 'bin/with-headroom'
    destination "#{ENV['HOME']}/bin"
  end
else
  raise NotImplementedError
end
