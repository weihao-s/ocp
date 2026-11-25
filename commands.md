## OpenShift Commands
Check all pending resources (for namespaces stuck in Terminating).
https://access.redhat.com/solutions/4165791
```
$ oc api-resources --verbs=list --namespaced -o name | xargs -t -n 1 oc get --show-kind --ignore-not-found -n $PROJECT_NAME
```

Access the cluster internally by SSHing into a control plane node.
```
$ ssh core@<master-node>
$ sudo -i

$ export KUBECONFIG=/etc/kubernetes/static-pod-resources/kube-apiserver-certs/secrets/node-kubeconfigs/localhost.kubeconfig
```

If the cluster API is not accessible, use the localhost-recovery kubeconfig instead.
```
$ ssh core@<master-node>
$ sudo -i

$ export KUBECONFIG=/etc/kubernetes/static-pod-resources/kube-apiserver-certs/secrets/node-kubeconfigs/localhost-recovery.kubeconfig
```

Explain CR specs in YAML format.
```
$ oc explain <resource> --recursive
```

Define default StorageClass.
```
$ oc patch storageclass standard -p '{"metadata": {"annotations": {"storageclass.kubernetes.io/is-default-class": "true"}}}'
```

## PV/VG/LV
### Create
```
$ pvcreate /dev/vdb
$ vgcreate vg_registry /dev/vdb
$ lvcreate -l 100%VG -n lv_registry vg_registry
$ mkfs.xfs /dev/vg_registry/lv_registry
$ mkdir -p /opt/registry
$ mount /dev/vg_registry/lv_registry /opt/registry

$ df -Th

$ vi /etc/fstab
/dev/mapper/vg_registry-lv_registry /opt/registry xfs defaults 0 0
```

### Extend
```
$ pvresize /dev/vdb
$ lvextend -l +100%FREE -r /dev/vg_registry/lv_registry
```

### Mirror Registry
```
# Backup /var/lib/containers
$ cp -a /var/lib/containers/ <BACKUP_LOCATION>

# Stop Quay Pod
$ systemctl stop quay-pod
$ systemctl status quay-pod
```
```
# Create New PV

$ sudo pvcreate /dev/sdb
$ sudo vgcreate prod /dev/sdb
$ sudo lvcreate -l 100%FREE -n mirror-registry prod
$ sudo lvdisplay
$ sudo mkfs.xfs /dev/prod/mirror-registry
```
```
# Mount PV

$ sudo mount /dev/prod/mirror-registry /var/lib/containers/storage
$ restorecon -R -v /var/lib/containers
$ cp -a <BACKUP_LOCATION> /var/lib/containers/

Configure fstab to permanently mount PV as well.
```

## S3 
```
$ dnf install s3cmd -y

$ s3cmd --configure
$ s3cmd ls s3://<BUCKET-NAME>
```

## OpenSSL
To check details of a certificate authority.
```
$ openssl x509 -in tls.crt -text -noout
```

## RPM Packages
Check if a package is installed.
```
$ rpm -qa | grep -i <packagename>
```

Download RPM file locally.
```
$ sudo yum download --resolve s3cmd --downloadonly --downloaddir=.
```

Install RPM file locally.
```
$ sudo yum -ivh <package-name.noarch.rpm>
```

Check which RPM provides a certain package.
```
$ yum whatprovides <name>
```

## rc configuration
```
$ vi ~/.bashrc

export HISTCONTROL=ignoredups:erasedups
export HISTSIZE=999999999
export HISTFILESIZE=999999999
shopt -s histappend
alias l='ls -lah'
alias vi='vim'

$ alias mycluster= "oc login -u ocpadmin https://api.ocp.labexample.com:6443"

$ source ~/.bashrc # to refersh
```
```
$ vi ~/.vimrc
autocmd FileType yaml setlocai ai ts=2 sw=2
```
```
# Enable Ctrl+S for reverse searching
$ stty -ixon
```
## tmux configuration
```
$ vi ~/.tmux.conf

set -g mouse on
set -g mode-keys vi

$ tmux
$ tmux source ~/.tmux.conf
```

## Replace text in vim with another
```
:%s/old/new/g
```

## Add spacings to certificates
```
:set number

:[starting line],[endingline]s/^/[no. of spaces]
(e.g: :77,111s/^/[6 spaces])

# Before
-----BEGIN CERTIFICATE-----
ABC123456ABC123456ABC123456ABC123456
ABC123456ABC123456ABC123456ABC123456
-----END CERTIFICATE-----

## After
      -----BEGIN CERTIFICATE-----
      ABC123456ABC123456ABC123456ABC123456
      ABC123456ABC123456ABC123456ABC123456
      -----END CERTIFICATE-----
```

## Setup Bastion as NFS Server + ETCD backup
```
$ sudo dnf install -y nfs-utils

$ sudo mkdir -p /var/etcd-backup

$ sudo vim /etc/exports
/var/etcd-backup 10.0.20.0/24(rw,sync,no_root_squash)

$ sudo exportfs -arv
$ sudo exportfs -s

$ sudo systemctl enable --now nfs-server
$ sudo firewall-cmd --permanent --add-service=nfs
$ sudo firewall-cmd --reload
```

## Converting Project Quay container to a service (for persistentcy upon reboot)
```
$ cd ~/.config/systemd/user
$ podman generate systemd --name quay-registry --files --new
$ mv container-quay-registry.service ~/.config/systemd/user/quay-registry.service
$ systemctl --user daemon-reload
$ sudo loginctl enable-linger admin
$ systemctl --user enable --now quay-registry.service
$ systemctl --user status quay-registry.service
```

## Make dnsmasq not fail upon reboot
```
$ sudo vim /etc/systemd/system/dnsmasq.service.d/override.conf

[Unit]
After=network-online.target
Wants=network-online.target

$ sudo systemctl daemon-reload
$ sudo systemctl cat dnsmasq
```

## Fix the ISO mounting on /etc/fstab
```
$ vi /etc/fstab
/opt/rhel-9.3-x84_64-dvd.iso /mnt/rhel9          iso9660    loop,ro,auto     0 0

$ sudo systemctl daemon-reload
$ sudo mount -a
```

## Autostart VMs upon infraKVM reboot
```
$ sudo virsh autostart <vm-name>
```

## DNS lookup with dig
Forward lookup.
```
$ dig +short example.com
127.0.0.1
```

Reverse lookup.
```
$ dig +short -x 127.0.0.1
example.com
```

## Search the node filesystem
Search from `/` and skip the virtual filesystems.
```
$ grep -rnw --exclude-dir={"proc","sys","dev","run"} / -e "RHCOS_WEBSERVER_HOST" 2>/dev/null
```
