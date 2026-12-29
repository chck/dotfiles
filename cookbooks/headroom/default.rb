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
  headroom_ready = %q(ax -f -m 2 --body http://127.0.0.1:8787/readyz | jq -se '.[0].service == "headroom-proxy" and .[0].ready == true' >/dev/null)
  execute 'wait for Headroom proxy' do
    command <<~SH
      for attempt in $(seq 1 120); do
        if #{headroom_ready}; then exit 0; fi
        sleep 2
      done
      echo "Headroom failed to start. Check launchctl print gui/$(id -u)/local.headroom.proxy and port 8787." >&2
      exit 1
    SH
    not_if headroom_ready
  end
else
  raise NotImplementedError
end
