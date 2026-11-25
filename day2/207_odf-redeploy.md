# ODF Reinstallation

### 1. Delete the StorageCluster
*   **Verify resource usage:** Ensure that no ODF PersistentVolumeClaims (PVCs) or ObjectBucketClaims (OBCs) are currently in use.
*   **Handle stuck resources:** Some resources will likely get stuck during deletion. You may need to manually remove their finalizers to force deletion.
*   **Cluster-wide resources to remove:** Look out for and delete the following cluster-wide items:
    *   `ocsinitialization`
    *   `storagesystems`
    *   `storagecluster`
    *   `cephcluster`
    *   `csidriver`
    *   `drivers`
*   **Delete the namespace:** Once the resources are cleared, remove the ODF namespace.

### 2. Clean the Disks
*   **Best practice:** The safest approach is to physically remove and re-add the disks.
*   **Alternative cleanup:** If removing the disks is not possible, execute the following commands on the nodes:
    *   `wipefs`
    *   `sgdisk --zap-all` (or your preferred disk zapping utility)
    *   `dd if=/dev/zero ...` *(Note: This is an extreme measure and usually unnecessary).*

### 3. Clear Residual Files from ODF Nodes
*   **Remove directories:** Delete the following directories to prevent installation conflicts:
    *   `/var/lib/rook`
    *   `/var/lib/cephcsi`

> ⚠️ **Important:** Failure to remove these directories will cause the reinstallation to fail due to residual data from the previous `cephcluster`.

*   **Optional:** Remove remaining Custom Resource Definitions (CRDs) as specified in the official documentation.