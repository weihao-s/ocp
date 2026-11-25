# OpenShift Installation
- [Pre-Deployment Script](predeployment.sh)
- [Commands](commands.md)
- [Implementation (master file)](implementation/190_implementation.adoc)

## 1. Overview & Variables
- [Variables & Feature Flags](implementation/000_vars.adoc)
- [Cluster Overview](implementation/191_cluster-overview.adoc)

## 2. Pre-Installation
- [Pre-Installation Main](implementation/192_pre-installation.adoc)
  - [RPM Source](implementation/192_010_rpm-source.adoc)
  - [DNS Setup](implementation/192_020_dns.adoc)
  - [NTP Setup](implementation/192_030_ntp.adoc)
  - [HAProxy Load Balancer](implementation/192_040_haproxy.adoc)
  - [HAProxy Keepalived](implementation/192_041_haproxy-keepalived.adoc)
  - [Nginx Load Balancer](implementation/192_045_nginx.adoc)
  - [Keepalived HA](implementation/192_046_keepalived.adoc)
  - [Podman Storage](implementation/192_050_podman-storage.adoc)
  - [Mirror Registry](implementation/192_060_mirror-registry.adoc)
  - [Mirror Registry HA](implementation/192_061_mirror-registry-ha.adoc)
  - [Mirroring Images](implementation/192_070_mirroring-images.adoc)
  - [Bastion Host](implementation/192_080_bastion.adoc)
  - [SSH Connectivity](implementation/192_090_ssh-connectivity.adoc)

## 3. Installation
- [Installation Main](implementation/193_installation.adoc)
  - [Agent-Based Installer (ABI)](implementation/193_installation-abi.adoc)
  - [User-Provisioned Infrastructure (UPI)](implementation/193_installation-upi.adoc)

## 4. Post-Installation
- [Post-Installation Main](implementation/194_post-installation.adoc)
  - [Operator Lifecycle Manager (OLM)](implementation/194_010_olm.adoc)
  - [OAuth Htpasswd Authentication](implementation/194_020_oauth-htpasswd.adoc)
  - [OAuth LDAP Authentication](implementation/194_021_oauth-ldap.adoc)
  - [Cluster Security](implementation/194_030_security.adoc)
  - [Node Labels & Taints](implementation/194_040_labels-taints.adoc)
  - [Machine Config Pool (MCP)](implementation/194_050_mcp.adoc)
  - [Post-Install NTP (UPI)](implementation/194_060_ntp.adoc)
  - [Trust user-ca-bundle (`proxy/cluster`)](implementation/194_070_user-ca-bundle.adoc)
  - [Ingress Certificates](implementation/194_071_ingress-cert.adoc)
  - [Etcd Configuration](implementation/194_080_etcd.adoc)
  - [Local Storage Operator (LSO)](implementation/194_090_lso.adoc)
  - [OpenShift Data Foundation (ODF)](implementation/194_091_odf.adoc)
  - [Logical Volume Manager Storage (LVMS)](implementation/194_092_lvms.adoc)
  - [Internal Image Registry](implementation/194_095_internal-image-registry.adoc)
  - [Cluster Monitoring](implementation/194_100_monitoring.adoc)
  - [Cluster Logging](implementation/194_110_logging.adoc)
  - [MetalLB Operator](implementation/194_120_metallb.adoc)
  - [OpenShift Virtualization (OCPVirt)](implementation/194_130_ocpvirt.adoc)
  - [Advanced Cluster Management (ACM)](implementation/194_150_acm.adoc)
  - [Advanced Cluster Security (ACS)](implementation/194_160_acs.adoc)
  - [GitOps (ArgoCD)](implementation/194_170_gitops.adoc)
  - [OpenShift APIs for Data Protection (OADP)](implementation/194_180_oadp.adoc)
  - [Quay Operator](implementation/194_190_quay.adoc)
  - [Compliance Operator](implementation/194_199_compliance.adoc)

# HyperShift Installation
- [HyperShift Main](implementation/195_hypershift.adoc)
  - [Advanced Cluster Management (ACM)](implementation/194_150_acm.adoc) (prerequisite)
  - [Hosted Control Planes](implementation/195_010_hosted-control-planes.adoc)
  - [Hosted Cluster Post-Installation](implementation/195_020_hosted-cluster-post-installation.adoc)

# Day 2 Operations
- [Cluster Upgrade](day2/202_cluster-upgrade.adoc)
- [EgressIP](day2/203_egressip.adoc)
- [OpenShiftSDN to OVNKubernetes Migration](day2/205_sdn-to-ovn-migration.adoc)
- [TCPDump](day2/206_tcpdump.adoc)
- [ODF Redeployment](day2/207_odf-redeploy.md)
