#!/usr/bin/env -S just --justfile

@default:
    just --list

# Bulk update Debian hosts
[working-directory('ansible')]
update-debservers *limit:
    @echo '{{ CYAN }}Updating Debian hosts...{{ NORMAL }}'
    ansible debserver --inventory hosts.ini --user root --forks 8 --timeout 5 \
        {{ if limit != '' { '--limit=' +replace(limit, ' ', ',') } else { '' } }} \
        -m apt -a \
        'update_cache=yes upgrade=yes autoclean=true autoremove=true'

# Copy quadlet directory to host and refresh units
[group('podman')]
[arg('host', short='h', long='host')]
[arg('dirs', pattern='.+')]
push-quadlet host='shipyard.lan' +dirs='':
    # The replace ensures tab-completion doesn't leave a trailing space, which
    # is NOT what we want for the rsync
    rsync -av --delete {{ prepend('containers/', replace(dirs, '/', '')) }} '{{ host }}:.config/containers/systemd'
    ssh {{ host }} systemctl --user daemon-reload

# Update Pi-Hole configuration on rift
[group('podman')]
[working-directory('ansible')]
push-pihole host='rift.lan':
    ansible-playbook --vault-id dzselfhost@dzselfhost.pw --inventory hosts.ini --limit {{ host }} \
    pihole-config.yml

# Create Podman secret on container host
[group('podman')]
create-secret name host='shipyard.lan':
    #!/bin/bash
    read -s -p 'Secret value: ' secret
    echo
    echo -n "$secret" | ssh '{{ host }}' podman secret create '{{ name }}' -

# Run a command with the Forgejo CLI
[group('forgejo')]
forgejo cmd *args:
    ssh root@forgejo.lan -- "su -l git -c 'forgejo -w /var/lib/forgejo -c /etc/forgejo/app.ini {{ cmd }} {{ args }}'"
