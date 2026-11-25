#!/bin/bash

# Function to generate Post-Installation Configurations (Called within Option 1)
generate_post_install_configs() {
    local deploy_dir="$1"
    local ocp_name="$2"
    local base_config_path=~/"${deploy_dir}"/configs

    echo "=== Creating Post-Installation Folders under configs/ ==="
    mkdir -pv "${base_config_path}"/{olm,mcp,certs,etcd,oauth,logging,monitoring,compliance}

    # MCP folder configurations
    echo "=== Generating MCP configs ==="
    cat <<EOF > "${base_config_path}"/mcp/mcp-infra.yaml
apiVersion: machineconfiguration.openshift.io/v1
kind: MachineConfigPool
metadata:
  name: infra
spec:
  machineConfigSelector:
    matchExpressions:
      - {key: machineconfiguration.openshift.io/role, operator: In, values: [worker,infra]}
  nodeSelector:
    matchLabels:
      node-role.kubernetes.io/infra: ""
EOF

    # ETCD folder configurations
    echo "=== Generating ETCD configs ==="
    cat <<EOF > "${base_config_path}"/etcd/etcd-backup.yaml
---
apiVersion: v1
kind: Namespace
metadata:
  name: ocp-etcd-backup
spec: {}
---
kind: ServiceAccount
apiVersion: v1
metadata:
  name: ocp-etcd-backup-sa
  namespace: ocp-etcd-backup
  labels:
    app: openshift-backup
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: cluster-etcd-backup
rules:
- apiGroups: [""]
  resources:
    - "nodes"
  verbs: ["get", "list"]
- apiGroups: [""]
  resources:
    - "pods"
    - "pods/log"
    - "pods/attach"
  verbs: ["get", "list", "create", "delete", "watch"]
- apiGroups: [""]
  resources:
    - "namespaces"
  verbs: ["get", "list", "create"]
---
kind: ClusterRoleBinding
apiVersion: rbac.authorization.k8s.io/v1
metadata:
  name: ocp-etcd-backup-binding
  labels:
    app: openshift-backup
subjects:
  - kind: ServiceAccount
    name: ocp-etcd-backup-sa
    namespace: ocp-etcd-backup
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: cluster-etcd-backup
EOF

    cat <<EOF > "${base_config_path}"/etcd/etcd-backup-cronjob.yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: openshift-backup
  namespace: ocp-etcd-backup
  labels:
    app: openshift-backup
spec:
  schedule: "0 18 * * *"
  concurrencyPolicy: Forbid
  successfulJobsHistoryLimit: 5
  failedJobsHistoryLimit: 5
  jobTemplate:
    spec:
      template:
        metadata:
          labels:
            app: openshift-backup
        spec:
          serviceAccountName: ocp-etcd-backup-sa
          restartPolicy: Never
          activeDeadlineSeconds: 500
          containers:
            - name: backup
              image: registry.redhat.io/openshift4/ose-cli:latest
              command:
                - /bin/bash
                - -c
                - |
                  set -e
                  MASTER_NODE=\$(oc get no -l node-role.kubernetes.io/master= --no-headers -o name | head -n 1)
                  echo "Starting backup on \$MASTER_NODE"
                  oc debug \$MASTER_NODE --to-namespace=ocp-etcd-backup -- bash -c \\
                  "chroot /host mkdir -p /root/backup && \\
                  (chroot /host mountpoint -q /root/backup || chroot /host mount -t nfs <nfs-server-IP>:<shared-path> /root/backup) && \\
                  chroot /host mkdir -p /root/backup/etcd && \\
                  chroot /host /usr/local/bin/cluster-backup.sh /root/backup/etcd && \\
                  chroot /host find /root/backup/etcd/ -type f -mtime +7 -delete && \\
                  chroot /host umount /root/backup"
EOF

    # OAuth folder configurations
    echo "=== Generating OAuth configs ==="
    cat <<EOF > "${base_config_path}"/oauth/oauth-htpasswd.yaml
apiVersion: config.openshift.io/v1
kind: OAuth
metadata:
  name: cluster
spec:
  identityProviders:
  - htpasswd:
      fileData:
        name: htpasswd
    mappingMethod: claim
    name: htpasswd
    type: HTPasswd
EOF

    cat <<EOF > "${base_config_path}"/oauth/oauth-ldap-secret.yaml
apiVersion: v1
kind: Secret
metadata:
  name: ldap-secret
  namespace: openshift-config
type: Opaque
data:
  bindPassword: <base64_encoded_bind_password>
EOF

    cat <<EOF > "${base_config_path}"/oauth/oauth-ldap-ca.yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: ldap-ca
  namespace: openshift-config
data:
  ca.crt: |
    -----BEGIN CERTIFICATE-----
    <LDAP CA HERE>
    -----END CERTIFICATE-----
EOF

    cat <<EOF > "${base_config_path}"/oauth/oauth-ldap.yaml
apiVersion: config.openshift.io/v1
kind: OAuth
metadata:
  name: cluster
spec:
  identityProviders:
  - htpasswd:
      fileData:
        name: htpasswd
    mappingMethod: claim
    name: htpasswd
    type: HTPasswd
  - ldap:
      attributes:
        email:
        - mail
        id:
        - sAMAccountName
        name:
        - cn
        preferredUsername:
        - sAMAccountName
      bindDN: CN=<bind-user>,OU=<service-accounts-ou>,DC=example,DC=com
      bindPassword:
        name: ldap-secret
      ca:
        name: ldap-ca
      insecure: false
      url: ldaps://ldaps.example.com/DC=example,DC=com?sAMAccountName?sub?(objectClass=*)
    mappingMethod: claim
    name: ldap
    type: LDAP
EOF

    cat <<EOF > "${base_config_path}"/oauth/ldap-sync.yaml
apiVersion: v1
kind: Namespace
metadata:
  name: ldap-sync
---
apiVersion: v1
kind: ServiceAccount
metadata:
  name: ldap-group-syncer
  namespace: ldap-sync
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: ldap-group-syncer
rules:
  - apiGroups:
      - user.openshift.io
    resources:
      - groups
    verbs:
      - get
      - list
      - create
      - update
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: ldap-group-syncer
subjects:
  - kind: ServiceAccount
    name: ldap-group-syncer
    namespace: ldap-sync
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: ldap-group-syncer
EOF

    cat <<EOF > "${base_config_path}"/oauth/ldap-sync-config-map.yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: ldap-group-syncer
  namespace: ldap-sync
data:
  sync.yaml: |                                        
    kind: LDAPSyncConfig
    apiVersion: v1
    url: ldaps://ldaps.example.com:636
    insecure: false
    bindDN: cn=admin,dc=example,dc=com         
    bindPassword:
      file: "/etc/secrets/bindPassword"
    ca: /etc/ldap-ca/ca.crt
    rfc2307:                                           
      groupsQuery:
        baseDN: "ou=groups,dc=example,dc=com"  
        scope: sub
        filter: "(objectClass=groupOfMembers)"
        derefAliases: never
        pageSize: 0
      groupUIDAttribute: dn
      groupNameAttributes: [ cn ]
      groupMembershipAttributes: [ member ]
      usersQuery:
        baseDN: "ou=users,dc=example,dc=com"   
        scope: sub
        derefAliases: never
        pageSize: 0
      userUIDAttribute: dn
      userNameAttributes: [ uid ]
      tolerateMemberNotFoundErrors: false
      tolerateMemberOutOfScopeErrors: false
EOF

    cat <<EOF > "${base_config_path}"/oauth/ldap-sync-cronjob.yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: ldap-group-syncer
  namespace: ldap-sync
spec:                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      
  schedule: "*/30 * * * *"                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 
  concurrencyPolicy: Forbid
  jobTemplate:
    spec:
      backoffLimit: 0
      ttlSecondsAfterFinished: 1800                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        
      template:
        spec:
          containers:
            - name: ldap-group-sync
              image: "registry.redhat.io/openshift4/ose-cli:latest"
              command:
                - "/bin/bash"
                - "-c"
                - "oc adm groups sync --sync-config=/etc/config/sync.yaml --confirm" 
              volumeMounts:
                - mountPath: "/etc/config"
                  name: "ldap-sync-volume"
                - mountPath: "/etc/secrets"
                  name: "ldap-bind-password"
                - mountPath: "/etc/ldap-ca"
                  name: "ldap-ca"
          volumes:
            - name: "ldap-sync-volume"
              configMap:
                name: "ldap-group-syncer"
            - name: "ldap-bind-password"
              secret:
                secretName: "ldap-secret"                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  
            - name: "ldap-ca"
              configMap:
                name: "ldap-ca"                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            
          restartPolicy: "Never"
          terminationGracePeriodSeconds: 30
          activeDeadlineSeconds: 500
          dnsPolicy: "ClusterFirst"
          serviceAccountName: "ldap-group-syncer"
EOF

    # Logging folder configurations
    echo "=== Generating Logging configs ==="
    cat <<EOF > "${base_config_path}"/logging/loki-objectbucketclaim.yaml
apiVersion: objectbucket.io/v1alpha1
kind: ObjectBucketClaim
metadata:
  name: loki-s3
  namespace: openshift-logging
spec:
  generateBucketName: loki-s3
  storageClassName: ocs-storagecluster-ceph-rgw
EOF

    cat <<EOF > "${base_config_path}"/logging/loki-s3-secret.yaml
apiVersion: v1
kind: Secret
metadata:
  name: loki-s3-secret
  namespace: openshift-logging
stringData:
  access_key_id: <ACCESS_KEY_ID>
  access_key_secret: <ACCESS_KEY_SECRET>
  bucketnames: <BUCKET_NAME>
  endpoint: https://rook-ceph-rgw-ocs-storagecluster-cephobjectstore.openshift-storage.svc:443
EOF

    cat <<EOF > "${base_config_path}"/logging/lokistack-cr.yaml
apiVersion: loki.grafana.com/v1
kind: LokiStack
metadata:
  name: lokistack
  namespace: openshift-logging
spec:
  limits:
    global: 
      retention:  
        days: 30
  managementState: Managed
  size: 1x.small
  storage:
    schemas:
      - effectiveDate: '2024-01-01'
        version: v13
    secret:
      name: loki-s3-secret
      type: s3
    tls:
      caName: openshift-service-ca.crt
      key: service-ca.crt
  storageClassName: ocs-storagecluster-ceph-rbd
  tenants:
    mode: openshift-logging
  template:
    compactor:
      nodeSelector:
        node-role.kubernetes.io/infra: ""
      tolerations:
      - effect: NoSchedule
        key: node-role.kubernetes.io/infra
        operator: Exists
    distributor:
      nodeSelector:
        node-role.kubernetes.io/infra: ""
      tolerations:
      - effect: NoSchedule
        key: node-role.kubernetes.io/infra
        operator: Exists
    gateway:
      nodeSelector:
        node-role.kubernetes.io/infra: ""
      tolerations:
      - effect: NoSchedule
        key: node-role.kubernetes.io/infra
        operator: Exists
    indexGateway:
      nodeSelector:
        node-role.kubernetes.io/infra: ""
      tolerations:
      - effect: NoSchedule
        key: node-role.kubernetes.io/infra
        operator: Exists
    ingester:
      nodeSelector:
        node-role.kubernetes.io/infra: ""
      tolerations:
      - effect: NoSchedule
        key: node-role.kubernetes.io/infra
        operator: Exists
    querier:
      nodeSelector:
        node-role.kubernetes.io/infra: ""
      tolerations:
      - effect: NoSchedule
        key: node-role.kubernetes.io/infra
        operator: Exists
    queryFrontend:
      nodeSelector:
        node-role.kubernetes.io/infra: ""
      tolerations:
      - effect: NoSchedule
        key: node-role.kubernetes.io/infra
        operator: Exists
    ruler:
      nodeSelector:
        node-role.kubernetes.io/infra: ""
      tolerations:
      - effect: NoSchedule
        key: node-role.kubernetes.io/infra
        operator: Exists  
EOF

    cat <<EOF > "${base_config_path}"/logging/clusterlogforwarder-cr.yaml
apiVersion: observability.openshift.io/v1
kind: ClusterLogForwarder
metadata:
  name: collector
  namespace: openshift-logging
spec:
  collector:
    tolerations:
    - key: node-role.kubernetes.io/infra
      operator: Exists
      effect: NoSchedule
    resources:
      limits:
        cpu: "1"
        memory: 2Gi
      requests:
        cpu: 500m
        memory: 1Gi
  managementState: Managed
  outputs:
  - lokiStack:
      authentication:
        token:
          from: serviceAccount
      target:
        name: lokistack
        namespace: openshift-logging
    name: default-lokistack
    type: lokiStack
    tls:
      ca:
        configMapName: openshift-service-ca.crt
        key: service-ca.crt
  pipelines:
  - inputRefs:
    - audit
    - application
    - infrastructure
    name: default-logstore
    outputRefs:     
    - default-lokistack
  serviceAccount:
    name: collector
EOF

    cat <<EOF > "${base_config_path}"/logging/uiplugin.yaml
apiVersion: observability.openshift.io/v1alpha1
kind: UIPlugin
metadata:
  name: logging
spec:
  type: Logging
  logging:
    lokiStack:
      name: lokistack  
EOF

    cat <<EOF > "${base_config_path}"/logging/logfilemetricexporter.yaml
apiVersion: logging.openshift.io/v1alpha1
kind: LogFileMetricExporter
metadata:
  name: instance
  namespace: openshift-logging
spec:
  resources:
    limits:
      cpu: 400m
    requests:
      cpu: 200m
      memory: 256Mi
EOF

    # Monitoring folder configurations
    echo "=== Generating Monitoring configs ==="
    cat <<EOF > "${base_config_path}"/monitoring/cluster-monitoring-config.yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: cluster-monitoring-config
  namespace: openshift-monitoring
data:
  config.yaml: |
    enableUserWorkload: true
    prometheusOperator:
      tolerations:
      - key: "node-role.kubernetes.io/infra"
        operator: "Exists"
        effect: "NoSchedule"
      nodeSelector:
        node-role.kubernetes.io/infra: ""
    prometheusK8s:
      volumeClaimTemplate:
        spec:
          storageClassName: <STORAGECLASS>
          resources:
            requests:
              storage: 500Gi
      retention: 15d
      retentionSize: 450GB
      tolerations:
      - key: "node-role.kubernetes.io/infra"
        operator: "Exists"
        effect: "NoSchedule"
      nodeSelector:
        node-role.kubernetes.io/infra: ""
    alertmanagerMain:
      volumeClaimTemplate:
        spec:
          storageClassName: <STORAGECLASS>
          resources:
            requests:
              storage: 10Gi
      tolerations:
      - key: "node-role.kubernetes.io/infra"
        operator: "Exists"
        effect: "NoSchedule"
      nodeSelector:
        node-role.kubernetes.io/infra: ""
    kubeStateMetrics:
      tolerations:
      - key: "node-role.kubernetes.io/infra"
        operator: "Exists"
        effect: "NoSchedule"
      nodeSelector:
        node-role.kubernetes.io/infra: ""
    telemeterClient:
      tolerations:
      - key: "node-role.kubernetes.io/infra"
        operator: "Exists"
        effect: "NoSchedule"
      nodeSelector:
        node-role.kubernetes.io/infra: ""
    metricsServer:
      tolerations:
      - key: "node-role.kubernetes.io/infra"
        operator: "Exists"
        effect: "NoSchedule"
      nodeSelector:
        node-role.kubernetes.io/infra: ""
    openshiftStateMetrics:
      tolerations:
      - key: "node-role.kubernetes.io/infra"
        operator: "Exists"
        effect: "NoSchedule"
      nodeSelector:
        node-role.kubernetes.io/infra: ""
    thanosQuerier:
      tolerations:
      - key: "node-role.kubernetes.io/infra"
        operator: "Exists"
        effect: "NoSchedule"
      nodeSelector:
        node-role.kubernetes.io/infra: ""
EOF

    cat <<EOF > "${base_config_path}"/monitoring/alertmanager.yaml
global:
  resolve_timeout: 5m
  smtp_smarthost: <SMTP-IP>:25
  smtp_from: <SMTP-EMAIL@example.com>
  smtp_require_tls: false
inhibit_rules:
- equal:
  - namespace
  - alertname
  source_matchers:
  - severity = critical
  target_matchers:
  - severity =~ warning|info
- equal:
  - namespace
  - alertname
  source_matchers:
  - severity = warning
  target_matchers:
  - severity = info
receivers:
- name: Default
- name: Watchdog
- name: Critical
  email_configs:
   - to: <SEND-ALERT-TO-EMAIL@example.com>
     headers:
       subject: 'CRITICAL OCP Alerts for ${ocp_name} cluster'
- name: Email
  email_configs:
   - to: <SEND-ALERT-TO-EMAIL@example.com>
     headers:
       subject: 'OCP Alerts for ${ocp_name} cluster'
route:
  group_by:
  - namespace
  group_interval: 5m
  group_wait: 30s
  receiver: Default
  repeat_interval: 24h
  routes:
  - matchers:
    - alertname = Watchdog
    receiver: Watchdog
  - matchers:
    - severity = critical
    receiver: Critical
  - matchers:
    - severity = warning
    receiver: Email
EOF

    # Compliance folder configurations
    echo "=== Generating Compliance configs ==="
    cat <<EOF > "${base_config_path}"/compliance/ocp-scansetting.yaml
apiVersion: compliance.openshift.io/v1alpha1
kind: ScanSetting
metadata:
  name: ocp-scansetting
  namespace: openshift-compliance
showNotApplicable: false
rawResultStorage:
  storageClassName: ocs-storagecluster-cephfs
  nodeSelector:
    node-role.kubernetes.io/worker: ''
  pvAccessModes:
    - ReadWriteMany
  rotation: 3
  size: 5Gi
  tolerations:
    - effect: NoExecute
      key: node.kubernetes.io/not-ready
      operator: Exists
      tolerationSeconds: 300
    - effect: NoExecute
      key: node.kubernetes.io/unreachable
      operator: Exists
      tolerationSeconds: 300
    - effect: NoSchedule
      key: node.kubernetes.io/memory-pressure
      operator: Exists
schedule: '00 20 * * *'
roles:
  - master
  - worker
maxRetryOnTimeout: 3
scanTolerations:
  - operator: Exists
EOF

    cat <<EOF > "${base_config_path}"/compliance/ocp-scansettingbinding.yaml
apiVersion: compliance.openshift.io/v1alpha1
kind: ScanSettingBinding
metadata:
  name: ocp-scansettingbinding
  namespace: openshift-compliance
profiles:
  - name: ocp4-cis
    kind: Profile
    apiGroup: compliance.openshift.io/v1alpha1
  - name: ocp4-cis-node
    kind: Profile
    apiGroup: compliance.openshift.io/v1alpha1
settingsRef:
  name: ocp-scansetting
  kind: ScanSetting
  apiGroup: compliance.openshift.io/v1alpha1
EOF

    cat <<EOF > "${base_config_path}"/compliance/scan-result-pod.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: scan-result
  namespace: openshift-compliance
spec:
  replicas: 1
  selector:
    matchLabels:
      app: scan-result
  template:
    metadata:
      labels:
        app: scan-result  
    spec:
      volumes:
        - name: cis-scan-volume
          persistentVolumeClaim:
            claimName: ocp4-cis
        - name: master-scan-volume
          persistentVolumeClaim:
            claimName: ocp4-cis-node-master
        - name: worker-scan-volume
          persistentVolumeClaim:
            claimName: ocp4-cis-node-worker
      containers:
        - name: container
          command:
            - sleep
          ports:
            - containerPort: 8080
              protocol: TCP
          imagePullPolicy: IfNotPresent
          volumeMounts:
            - name: cis-scan-volume
              mountPath: /cis-scan-results
            - name: master-scan-volume
              mountPath: /master-scan-results
            - name: worker-scan-volume
              mountPath: /worker-scan-results
          terminationMessagePolicy: File
          image: registry.redhat.io/ubi8/ubi:latest
          args:
            - '2000'
      restartPolicy: Always
      terminationGracePeriodSeconds: 30
      dnsPolicy: ClusterFirst
      securityContext: {}
EOF

    cat <<EOF > "${base_config_path}"/compliance/ingress-tls-patch.yaml
apiVersion: operator.openshift.io/v1
kind: IngressController
metadata:
  name: default
  namespace: openshift-ingress-operator
spec:
  tlsSecurityProfile:
    type: Custom
    custom:
      minTLSVersion: VersionTLS12
      ciphers:
      - ECDHE-ECDSA-AES128-GCM-SHA256
      - ECDHE-RSA-AES128-GCM-SHA256
      - ECDHE-ECDSA-CHACHA20-POLY1305
      - ECDHE-RSA-AES256-GCM-SHA384
      - ECDHE-RSA-CHACHA20-POLY1305
      - ECDHE-ECDSA-AES256-GCM-SHA384
      - TLS_AES_128_GCM_SHA256
      - TLS_AES_256_GCM_SHA384
      - TLS_CHACHA20_POLY1305_SHA256
EOF

    cat <<EOF > "${base_config_path}"/compliance/multi-tenancy-template.yaml
apiVersion: template.openshift.io/v1
kind: Template
metadata:
  name: multi-tenancy-project-request
  namespace: openshift-config
objects:
- apiVersion: project.openshift.io/v1
  kind: Project
  metadata:
    annotations:
      openshift.io/description: \${PROJECT_DESCRIPTION}
      openshift.io/display-name: \${PROJECT_DISPLAYNAME}
      openshift.io/requester: \${PROJECT_REQUESTING_USER}
    name: \${PROJECT_NAME}
- apiVersion: rbac.authorization.k8s.io/v1
  kind: RoleBinding
  metadata:
    name: admin
    namespace: \${PROJECT_NAME}
  roleRef:
    apiGroup: rbac.authorization.k8s.io
    kind: ClusterRole
    name: admin
  subjects:
  - apiGroup: rbac.authorization.k8s.io
    kind: User
    name: \${PROJECT_ADMIN_USER}
- apiVersion: networking.k8s.io/v1
  kind: NetworkPolicy
  metadata:
    name: allow-from-kube-apiserver-operator
  spec:
    ingress:
    - from:
      - namespaceSelector:
          matchLabels:
            kubernetes.io/metadata.name: openshift-kube-apiserver-operator
        podSelector:
          matchLabels:
            app: kube-apiserver-operator
    policyTypes:
    - Ingress
- apiVersion: networking.k8s.io/v1
  kind: NetworkPolicy
  metadata:
    name: allow-same-namespace
  spec:
    podSelector: {}
    ingress:
    - from:
      - podSelector: {}
- apiVersion: networking.k8s.io/v1
  kind: NetworkPolicy
  metadata:
    name: allow-from-openshift-monitoring
  spec:
    ingress:
    - from:
      - namespaceSelector:
          matchLabels:
            network.openshift.io/policy-group: monitoring
    podSelector: {}
    policyTypes:
    - Ingress
- apiVersion: networking.k8s.io/v1
  kind: NetworkPolicy
  metadata:
    name: allow-from-openshift-ingress
  spec:
    ingress:
    - from:
      - namespaceSelector:
          matchLabels:
            policy-group.network.openshift.io/ingress: ""
    podSelector: {}
    policyTypes:
    - Ingress
- apiVersion: networking.k8s.io/v1
  kind: NetworkPolicy
  metadata:
    name: allow-from-openshift-console
  spec:
    ingress:
    - from:
      - namespaceSelector:
          matchLabels:
            kubernetes.io/metadata.name: openshift-console
    podSelector: {}
    policyTypes:
    - Ingress
- apiVersion: networking.k8s.io/v1
  kind: NetworkPolicy
  metadata:
    name: deny-by-default
  spec:
    podSelector: {}
    policyTypes:
    - Ingress
    ingress: []
parameters:
- name: PROJECT_NAME
- name: PROJECT_DISPLAYNAME
- name: PROJECT_DESCRIPTION
- name: PROJECT_ADMIN_USER
- name: PROJECT_REQUESTING_USER
EOF

    cat <<EOF > "${base_config_path}"/compliance/project-config.yaml
apiVersion: config.openshift.io/v1
kind: Project
metadata:
  name: cluster
spec:
  projectRequestTemplate:
    name: multi-tenancy-project-request
EOF

    cat <<EOF > "${base_config_path}"/compliance/netpol.yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-from-kube-apiserver-operator
spec:
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: openshift-kube-apiserver-operator
      podSelector:
        matchLabels:
          app: kube-apiserver-operator
  policyTypes:
  - Ingress
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-same-namespace
spec:
  podSelector: {}
  ingress:
  - from:
    - podSelector: {}
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-from-openshift-monitoring
spec:
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          network.openshift.io/policy-group: monitoring
  podSelector: {}
  policyTypes:
  - Ingress
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-from-openshift-ingress
spec:
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          policy-group.network.openshift.io/ingress: ""
  podSelector: {}
  policyTypes:
  - Ingress
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-from-openshift-console
spec:
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: openshift-console
  podSelector: {}
  policyTypes:
  - Ingress
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: deny-by-default
spec:
  podSelector: {}
  policyTypes:
  - Ingress
  ingress: []
EOF

    cat <<EOF > "${base_config_path}"/compliance/ocp4-cis-excluding-scc.yaml
apiVersion: compliance.openshift.io/v1alpha1
kind: TailoredProfile
metadata:
  name: ocp4-cis-excluding-scc
  namespace: openshift-compliance
spec:
  title: "Custom TailoredProfile that excludes SCCs from ocp4-cis"
  extends: ocp4-cis
  description: "Excluding specific SCCs from OCP-CIS rules for storage and internal services, and exempting platform namespaces from the network policy rule"
  setValues:
  - name: ocp4-var-sccs-with-allowed-capabilities-regex
    rationale: "To exclude extra SCC's from OCP-CIS rule"
    value: ^noobaa$|^rook-ceph-csi$|^privileged|^hostnetwork-v2|^nonroot-v2|^restricted-v2$|^noobaa-endpoint$|^rook-ceph$
  - name: ocp4-var-network-policies-namespaces-exempt-regex
    rationale: "Platform namespaces that do not use the openshift- or kube- prefix do not need a NetworkPolicy. The openshift and kube prefixes stay in the regex."
    value: "^openshift.*|^kube.*|^default\$|^open-cluster-management.*|^multicluster-engine\$|^metallb-system\$|^stackrox\$|^quay-enterprise\$|^ldap-sync\$|^rhacs-operator\$|^hypershift\$|^clusters.*|^local-cluster\$|^openshift-adp\$"
EOF

    cat <<EOF > "${base_config_path}"/compliance/allowed-registries-patch.yaml
spec:
  registrySources:
    allowedRegistries:
    - quay.io
    - registry.connect.redhat.com
    - registry.redhat.io
    - registry.k8s.io
    - image-registry.openshift-image-registry.svc:5000
    - {ocp_mirror_registry_server}:8443
EOF

    cat <<EOF > "${base_config_path}"/compliance/allowed-registries-import-patch.yaml
spec:
  allowedRegistriesForImport:
  - domainName: {ocp_mirror_registry_server}:8443
    insecure: false
  - domainName: image-registry.openshift-image-registry.svc:5000
    insecure: false
EOF
}

# Function for Choice 1: Standard OpenShift Clients + Configs (Base & Post-Install)
download_ocp_packages() {
    read -p "Enter OpenShift version (e.g., 4.14.0): " VERSION
    read -p "Enter Cluster Name: " ocp_name
    read -p "Do you want to download and install (extract) the package files? (y/n): " install_pkgs

    # Set the deployment folder name
    deploy_dir="ocp-${ocp_name}-installation"

    # Create base directories including haproxy and keepalived subfolders inside configs
    mkdir -pv ~/"${deploy_dir}"/{binaries,configs/haproxy,configs/keepalived,install,backups}

    if [[ "$install_pkgs" =~ ^[Yy]$ ]]; then
        ocp_base="https://mirror.openshift.com/pub/openshift-v4/clients/ocp/${VERSION}"

        URLS=(
            "${ocp_base}/oc-mirror.tar.gz"
            "${ocp_base}/openshift-install-linux-${VERSION}.tar.gz"
            "${ocp_base}/openshift-client-linux-${VERSION}.tar.gz"
            "https://mirror.openshift.com/pub/openshift-v4/amd64/clients/butane/latest/butane"
            "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip"
        )

        echo "=== Starting OCP & AWS CLI Downloads ==="
        for URL in "${URLS[@]}"; do
            wget -c "$URL" -P ~/"${deploy_dir}"/binaries
        done

        cd ~/"${deploy_dir}"/binaries || exit

        echo "=== Extracting OCP Binaries & Tools ==="
        for FILE in oc-mirror.tar.gz openshift-install-linux-${VERSION}.tar.gz openshift-client-linux-${VERSION}.tar.gz; do
            if [ -f "$FILE" ]; then
                tar -xvf "$FILE"
                rm -f "$FILE"
            fi
        done

        # Remove the README.md if it was extracted from tarballs
        rm -f README.md

        chmod 755 butane oc kubectl openshift-install oc-mirror 2>/dev/null
    else
        echo "=== Skipping package download and install ==="
    fi

    echo "=== Generating Sample Docker Config ==="
    cat <<EOF > ~/"${deploy_dir}"/configs/sample-docker-config.json
{
  "auths": {
    "{ocp_mirror_registry_server}:8443": {
      "auth": "YWRtaW46cGFzc3dvcmQ="
    }
  }
}
EOF

    echo "=== Generating HAProxy config ==="
    cat <<EOF > ~/"${deploy_dir}"/configs/haproxy/haproxy.cfg
global
    log       127.0.0.1 local2
    pidfile   /var/run/haproxy.pid
    maxconn   4000
    daemon
defaults
    mode                http
    log                 global
    option              dontlognull
    option http-server-close
    option              redispatch
    retries             3
    timeout http-request  10s
    timeout queue         1m
    timeout connect       10s
    timeout client        1m
    timeout server        1m
    timeout http-keep-alive 10s
    timeout check         10s
    maxconn               3000

listen stats
    bind localhost:9000
    mode http
    stats enable
    stats uri /

listen api-server-6443
    bind *:6443
    mode tcp
    balance source
    server bootstrap bootstrap.${ocp_name}.{ocp_domain}:6443 check inter 1s
    server master1 master1.${ocp_name}.{ocp_domain}:6443 check inter 1s
    server master2 master2.${ocp_name}.{ocp_domain}:6443 check inter 1s
    server master3 master3.${ocp_name}.{ocp_domain}:6443 check inter 1s

listen machine-config-server-22623
    bind *:22623
    mode tcp
    balance source
    server bootstrap bootstrap.${ocp_name}.{ocp_domain}:22623 check inter 1s
    server master1 master1.${ocp_name}.{ocp_domain}:22623 check inter 1s
    server master2 master2.${ocp_name}.{ocp_domain}:22623 check inter 1s
    server master3 master3.${ocp_name}.{ocp_domain}:22623 check inter 1s

listen ingress-router-443
    bind *:443
    mode tcp
    balance source
    server worker1 worker1.${ocp_name}.{ocp_domain}:443 check inter 1s
    server worker2 worker2.${ocp_name}.{ocp_domain}:443 check inter 1s

listen ingress-router-80
    bind *:80
    mode tcp
    balance source
    server worker1 worker1.${ocp_name}.{ocp_domain}:80 check inter 1s
    server worker2 worker2.${ocp_name}.{ocp_domain}:80 check inter 1s
EOF

    echo "=== Generating Keepalived configs ==="
    cat <<EOF > ~/"${deploy_dir}"/configs/keepalived/keepalived.conf-ACTIVE
vrrp_script chk_haproxy {
    script "pidof haproxy"
    interval 2
}

vrrp_instance VI_1 {
    state MASTER
    interface <NETWORK-INTERFACE-NAME>
    virtual_router_id 51
    priority 200
    advert_int 1

    unicast_src_ip <MASTER-LB-IP>
    unicast_peer {
        <BACKUP-LB-IP>
    }

    authentication {
        auth_type PASS
        auth_pass password
    }

    virtual_ipaddress {
        <LB-VIP>
    }

    track_script {
        chk_haproxy
    }
}
EOF

    cat <<EOF > ~/"${deploy_dir}"/configs/keepalived/keepalived.conf-PASSIVE
vrrp_script chk_haproxy {
    script "pidof haproxy"
    interval 2
}

vrrp_instance VI_1 {
    state BACKUP
    interface <NETWORK-INTERFACE-NAME>
    virtual_router_id 51
    priority 100
    advert_int 1

    unicast_src_ip <BACKUP-LB-IP>
    unicast_peer {
        <MASTER-LB-IP>
    }

    authentication {
        auth_type PASS
        auth_pass password
    }

    virtual_ipaddress {
        <LB-VIP>
    }

    track_script {
        chk_haproxy
    }
}
EOF

    echo "=== Generating OCP Config Templates in backups/ ==="
    
    # Generate install-config.yaml
    cat <<EOF > ~/"${deploy_dir}"/backups/install-config.yaml
apiVersion: v1
baseDomain: {ocp_domain}
compute:
- architecture: amd64
  hyperthreading: Enabled
  name: worker
  replicas: 0
controlPlane:
  architecture: amd64
  hyperthreading: Enabled
  name: master
  replicas: 3
metadata:
  name: ${ocp_name}
networking:
  clusterNetwork:
  - cidr: 10.128.0.0/16
    hostPrefix: 23
  machineNetwork:
  - cidr: 10.0.20.0/24
  networkType: OVNKubernetes
  serviceNetwork:
  - 172.30.0.0/16
fips: false
platform:
  none: {}
pullSecret: '{"auths":{"{ocp_mirror_registry_server}:8443":{"auth":"YWRtaW46cGFzc3dvcmQ="}}}'
sshKey: 'ssh-ed25519 AAAAC3NzaC1lZ....'
additionalTrustBundle: |
  -----BEGIN CERTIFICATE-----
   <mirror-registry-cert>
  -----END CERTIFICATE-----
imageContentSources:
  - mirrors:
    - {ocp_mirror_registry_server}:8443/openshift/release-images
    source: quay.io/openshift-release-dev/ocp-release
  - mirrors:
    - {ocp_mirror_registry_server}:8443/openshift/release
    source: quay.io/openshift-release-dev/ocp-v4.0-art-dev
EOF

    # Generate agent-config.yaml
    cat <<EOF > ~/"${deploy_dir}"/backups/agent-config.yaml
apiVersion: v1alpha1
kind: AgentConfig
metadata:
  name: ${ocp_name}
rendezvousIP: 10.0.20.x
additionalNTPSources:
  - 10.0.20.x
hosts:
  - hostname: node1.${ocp_name}.{ocp_domain}
    role: master
    rootDeviceHints:
      wwn: "0x60...."
    interfaces:
      - name: ens1f0np0
        macAddress: "xx:xx:xx:xx:xx:xx"
      - name: ens1f1np1
        macAddress: "xx:xx:xx:xx:xx:xx"
    networkConfig:
      interfaces:
        - name: ens1f0np0
          type: ethernet
          state: up
          ipv4:
            enabled: false
          ipv6:
            enabled: false
        - name: ens1f1np1
          type: ethernet
          state: up
          ipv4:
            enabled: false
          ipv6:
            enabled: false
        - name: bond0
          type: bond
          state: up
          link-aggregation:
            mode: 802.3ad
            options:
              miimon: "100"
              lacp_rate: "fast"
            port:
              - ens1f0np0
              - ens1f1np1
          ipv4:
            enabled: true
            address:
              - ip: 10.0.20.x
                prefix-length: 24
            dhcp: false
          ipv6:
            enabled: false
            dhcp: false
      dns-resolver:
        config:
          server:
            - 10.0.20.x
      routes:
        config:
          - destination: 0.0.0.0/0
            next-hop-address: 10.0.20.x
            next-hop-interface: bond0
            table-id: 254
  - hostname: node2.${ocp_name}.{ocp_domain}
    role: master
    rootDeviceHints:
      wwn: "0x60...."
    interfaces:
      - name: ens1f0np0
        macAddress: "xx:xx:xx:xx:xx:xx"
      - name: ens1f1np1
        macAddress: "xx:xx:xx:xx:xx:xx"
    networkConfig:
      interfaces:
        - name: ens1f0np0
          type: ethernet
          state: up
          ipv4:
            enabled: false
          ipv6:
            enabled: false
        - name: ens1f1np1
          type: ethernet
          state: up
          ipv4:
            enabled: false
          ipv6:
            enabled: false
        - name: bond0
          type: bond
          state: up
          link-aggregation:
            mode: 802.3ad
            options:
              miimon: "100"
              lacp_rate: "fast"
            port:
              - ens1f0np0
              - ens1f1np1
          ipv4:
            enabled: true
            address:
              - ip: 10.0.20.x
                prefix-length: 24
            dhcp: false
          ipv6:
            enabled: false
            dhcp: false
      dns-resolver:
        config:
          server:
            - 10.0.20.x
      routes:
        config:
          - destination: 0.0.0.0/0
            next-hop-address: 10.0.20.x
            next-hop-interface: bond0
            table-id: 254
  - hostname: node3.${ocp_name}.{ocp_domain}
    role: master
    rootDeviceHints:
      wwn: "0x60...."
    interfaces:
      - name: ens1f0np0
        macAddress: "xx:xx:xx:xx:xx:xx"
      - name: ens1f1np1
        macAddress: "xx:xx:xx:xx:xx:xx"
    networkConfig:
      interfaces:
        - name: ens1f0np0
          type: ethernet
          state: up
          ipv4:
            enabled: false
          ipv6:
            enabled: false
        - name: ens1f1np1
          type: ethernet
          state: up
          ipv4:
            enabled: false
          ipv6:
            enabled: false
        - name: bond0
          type: bond
          state: up
          link-aggregation:
            mode: 802.3ad
            options:
              miimon: "100"
              lacp_rate: "fast"
            port:
              - ens1f0np0
              - ens1f1np1
          ipv4:
            enabled: true
            address:
              - ip: 10.0.20.x
                prefix-length: 24
            dhcp: false
          ipv6:
            enabled: false
            dhcp: false
      dns-resolver:
        config:
          server:
            - 10.0.20.x
      routes:
        config:
          - destination: 0.0.0.0/0
            next-hop-address: 10.0.20.x
            next-hop-interface: bond0
            table-id: 254
EOF

    # Prompt user for Post-Install config generation
    read -p "Do you want to generate post-install configs as well? (y/n): " gen_post_install
    if [[ "$gen_post_install" =~ ^[Yy]$ ]]; then
        generate_post_install_configs "$deploy_dir" "$ocp_name"
    fi

    # Final tar of the project directory
    cd ~
    echo "=== Compressing into tar ==="
    tar -cvzf "${deploy_dir}-ocp-packages.tar.gz" "${deploy_dir}"
    echo "=== Finished! Package created: ${deploy_dir}-ocp-packages.tar.gz ==="
}

# Function for Choice 2: Mirror Registry + OC & OC-Mirror (Flat structure)
download_mirror_packages() {
    read -p "Enter OpenShift version (e.g., 4.14.0): " VERSION
    read -p "Do you want to download and install (extract) the package files? (y/n): " install_pkgs

    # Set specific name for Option 2 folder
    deploy_dir="mirror-registry-installation"

    # Create the single flat folder
    mkdir -pv ~/"${deploy_dir}"

    if [[ "$install_pkgs" =~ ^[Yy]$ ]]; then
        ocp_base="https://mirror.openshift.com/pub/openshift-v4/clients/ocp/${VERSION}"

        URLS=(
            "https://mirror.openshift.com/pub/cgw/mirror-registry/latest/mirror-registry-amd64.tar.gz"
            "${ocp_base}/oc-mirror.tar.gz"
            "${ocp_base}/openshift-client-linux-${VERSION}.tar.gz"
        )

        echo "=== Starting Mirror Registry & Tool Downloads ==="
        for URL in "${URLS[@]}"; do
            wget -c "$URL" -P ~/"${deploy_dir}"
        done

        cd ~/"${deploy_dir}" || exit

        echo "=== Extracting Binaries wholesale into directory ==="
        for FILE in mirror-registry-amd64.tar.gz oc-mirror.tar.gz openshift-client-linux-${VERSION}.tar.gz; do
            if [ -f "$FILE" ]; then
                tar -xvf "$FILE"
                rm -f "$FILE"
            fi
        done

        # Remove the README.md if it was extracted from the tarballs
        rm -f README.md

        chmod 755 mirror-registry oc kubectl oc-mirror 2>/dev/null
    else
        echo "=== Skipping package download and install ==="
    fi

    echo "=== Generating Sample Docker Config ==="
    cat <<EOF > ~/"${deploy_dir}"/sample-docker-config.json
{
  "auths": {
    "{ocp_mirror_registry_server}:8443": {
      "auth": "YWRtaW46cGFzc3dvcmQ="
    }
  }
}
EOF

    echo "=== Generating imageset-config.yaml Configuration ==="
    cat <<EOF > ~/"${deploy_dir}"/imageset-config.yaml
apiVersion: mirror.openshift.io/v2alpha1
kind: ImageSetConfiguration
mirror:
  platform:
    architectures:
      - amd64
    channels:
      - name: stable-${VERSION%.*}
        type: ocp
        minVersion: ${VERSION}
        maxVersion: ${VERSION}
  operators:
    - catalog: registry.redhat.io/redhat/redhat-operator-index:v${VERSION%.*}
      packages:
        - name: kubevirt-hyperconverged
          channels:
            - name: stable
        - name: kubernetes-nmstate-operator
          channels:
            - name: stable
        - name: node-maintenance-operator
          channels:
            - name: stable
        - name: node-healthcheck-operator
          channels:
            - name: stable
        - name: redhat-oadp-operator
          channels:
            - name: stable
        - name: web-terminal
          channels:
            - name: fast
        - name: cincinnati-operator
          channels:
            - name: v1
        - name: cluster-kube-descheduler-operator
          channels:
            - name: stable
        - name: cluster-logging
          channels:
            - name: stable-6.6
        - name: loki-operator
          channels:
            - name: stable-6.6
        - name: compliance-operator
          channels:
            - name: stable
        - name: cluster-observability-operator
          channels:
            - name: stable
        - name: metallb-operator
          channels:
            - name: stable
        - name: ocs-operator
          channels:
            - name: stable-${VERSION%.*}
        - name: odf-operator
          channels:
            - name: stable-${VERSION%.*}
        - name: mcg-operator
          channels:
            - name: stable-${VERSION%.*}
        - name: odf-csi-addons-operator
          channels:
            - name: stable-${VERSION%.*}
        - name: ocs-client-operator
          channels:
            - name: stable-${VERSION%.*}
        - name: odf-prometheus-operator
          channels:
            - name: stable-${VERSION%.*}
        - name: recipe
          channels:
            - name: stable-${VERSION%.*}
        - name: rook-ceph-operator
          channels:
            - name: stable-${VERSION%.*}
        - name: cephcsi-operator
          channels:
            - name: stable-${VERSION%.*}
        - name: odf-dependencies
          channels:
            - name: stable-${VERSION%.*}
        - name: odf-external-snapshotter-operator
          channels:
            - name: stable-${VERSION%.*}
        - name: local-storage-operator
          channels:
            - name: stable
        - name: lvms-operator
          channels:
            - name: stable-${VERSION%.*}
        - name: advanced-cluster-management
          channels:
            - name: release-2.16
        - name: multicluster-engine
        - name: rhacs-operator
          channels:
            - name: stable
        - name: openshift-gitops-operator
          channels:
            - name: latest
        - name: quay-operator
          channels:
            - name: stable-3.17
        - name: odf-multicluster-orchestrator
          channels:
            - name: stable-${VERSION%.*}
        - name: odr-cluster-operator
          channels:
            - name: stable-${VERSION%.*}
        - name: odr-hub-operator
          channels:
            - name: stable-${VERSION%.*}
  additionalImages:
    - name: registry.redhat.io/ubi8/ubi:latest
    - name: registry.redhat.io/compliance/openshift-compliance-must-gather-rhel8:latest
    - name: registry.redhat.io/lvms4/lvms-must-gather-rhel9:v${VERSION%.*}
    - name: registry.redhat.io/odf4/odf-must-gather-rhel9:v${VERSION%.*}
    - name: registry.redhat.io/container-native-virtualization/cnv-must-gather-rhel9:v${VERSION%.*}
    - name: registry.redhat.io/openshift4/ose-cli:latest
    - name: registry.redhat.io/rhel8/support-tools:latest
    - name: registry.redhat.io/compliance/oc-compliance-rhel8:stable
    # etcd performance test tool: replace with an image approved and mirrored for this environment
    - name: <approved-registry>/openshift-etcd-suite:<tag>
    - name: quay.io/openshifttest/hello-openshift:1.2.0
EOF

    # Final tar of the flat mirror registry directory
    cd ~
    echo "=== Compressing into tar ==="
    tar -cvzf "${deploy_dir}.tar.gz" "${deploy_dir}"
    echo "=== Finished! Package created: ${deploy_dir}.tar.gz ==="
}

# --- MAIN MENU ---
clear
echo "=========================================="
echo "    OpenShift Deployment Helper Tool"
echo "=========================================="
echo "1) Download Packages & Generate Configs For Bastion"
echo "2) Download Packages For Mirror Registry"
echo "q) Quit"
echo "=========================================="
read -p "Select an option: " choice

case $choice in
    1)
        download_ocp_packages
        ;;
    2)
        download_mirror_packages
        ;;
    q|Q)
        echo "Exiting..."
        exit 0
        ;;
    *)
        echo "Invalid selection."
        ;;
esac