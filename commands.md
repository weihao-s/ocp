## OpenShift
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

Explain CR specs in YAML format.
```
$ oc explain <resource> --recursive
```

Search the node filesystem from `/`, skipping the virtual filesystems.
```
$ grep -rnw --exclude-dir={"proc","sys","dev","run"} / -e "RHCOS_WEBSERVER_HOST" 2>/dev/null
```

## Storage
### Create a PV/VG/LV
```
$ sudo pvcreate /dev/vdb
$ sudo vgcreate vg_registry /dev/vdb
$ sudo lvcreate -l 100%VG -n lv_registry vg_registry
$ sudo mkfs.xfs /dev/vg_registry/lv_registry
$ sudo mkdir -p /opt/registry
$ sudo mount /dev/vg_registry/lv_registry /opt/registry

$ df -Th

$ sudo vi /etc/fstab
/dev/mapper/vg_registry-lv_registry /opt/registry xfs defaults 0 0
```

### Extend a PV/LV
```
$ sudo pvresize /dev/vdb
$ sudo lvextend -l +100%FREE -r /dev/vg_registry/lv_registry
```

### Move the mirror registry storage to a new PV
```
# Stop the Quay pod
$ sudo systemctl stop quay-pod
$ sudo systemctl status quay-pod

# Back up /var/lib/containers
$ sudo cp -a /var/lib/containers/. <BACKUP_LOCATION>
```
```
# Create the new PV
$ sudo pvcreate /dev/sdb
$ sudo vgcreate prod /dev/sdb
$ sudo lvcreate -l 100%FREE -n mirror-registry prod
$ sudo lvdisplay
$ sudo mkfs.xfs /dev/prod/mirror-registry
```
```
# Mount the new PV and restore the data
$ sudo mount /dev/prod/mirror-registry /var/lib/containers/storage
$ sudo cp -a <BACKUP_LOCATION>/. /var/lib/containers/
$ sudo restorecon -R -v /var/lib/containers

# Start the Quay pod
$ sudo systemctl start quay-pod
```
Add the new mount to `/etc/fstab` so it persists across reboots.

### /etc/fstab
```
$ sudo vi /etc/fstab
/opt/rhel-9.3-x86_64-dvd.iso /mnt/rhel9          iso9660    loop,ro,auto     0 0

$ sudo systemctl daemon-reload
$ sudo mount -a
```

### Setup Bastion as NFS Server + ETCD backup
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

### S3
```
$ sudo dnf install s3cmd -y

$ s3cmd --configure
$ s3cmd ls s3://<BUCKET-NAME>
```

## Certificates
Check the details of a certificate or certificate authority.
```
$ openssl x509 -in tls.crt -text -noout
```

Add spacing in front of a certificate in vim (for example, to indent it inside YAML).
```
:set number

:[starting line],[ending line]s/^/[no. of spaces]
(e.g: :77,111s/^/      )

# Before
-----BEGIN CERTIFICATE-----
ABC123456ABC123456ABC123456ABC123456
ABC123456ABC123456ABC123456ABC123456
-----END CERTIFICATE-----

# After
      -----BEGIN CERTIFICATE-----
      ABC123456ABC123456ABC123456ABC123456
      ABC123456ABC123456ABC123456ABC123456
      -----END CERTIFICATE-----
```

## RPM Packages
Check if a package is installed.
```
$ rpm -qa | grep -i <packagename>
```

Check which RPM provides a certain package or file.
```
$ dnf whatprovides <name>
```

Download an RPM and its dependencies locally.
```
$ sudo dnf download --resolve <package-name> --downloaddir=.
```

Install a local RPM file.
```
$ sudo rpm -ivh <package-name.noarch.rpm>
```

## Shell Setup
### bashrc
```
$ vi ~/.bashrc

export HISTCONTROL=ignoredups:erasedups
export HISTSIZE=999999999
export HISTFILESIZE=999999999
shopt -s histappend
alias l='ls -lah'
alias vi='vim'
alias mycluster="oc login -u ocpadmin https://api.<cluster>.example.com:6443"

$ source ~/.bashrc # to refresh
```

Enable Ctrl+S for forward history search (after Ctrl+R).
```
$ stty -ixon
```

### tmux
```
$ vi ~/.tmux.conf

set -g mouse on
set -g mode-keys vi

$ tmux
$ tmux source ~/.tmux.conf
```

### vim: replace text
```
:%s/old/new/g
```
