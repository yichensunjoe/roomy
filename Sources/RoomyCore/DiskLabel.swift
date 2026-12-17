import Foundation

/// Annotates special virtual disks, local AI model weights, and system images in the Biggest Files list
/// so users understand what owns each giant file and how to manage it safely without corrupting VMs or backups.
public enum DiskLabel {
    public static func describe(_ fullPath: String) -> String? {
        let lower = fullPath.lowercased()
        let name = (fullPath as NSString).lastPathComponent.lowercased()

        // Docker Desktop & OrbStack
        if name == "docker.raw" || name == "docker.qcow2" || lower.contains("/com.docker.docker/data/vms/") {
            return Loc.t("Docker 虚拟磁盘 · 请在 Docker Desktop 设置中调整或清理镜像", "Docker virtual disk · Manage inside Docker Desktop")
        }
        if lower.contains("/.orbstack/") || lower.contains("/orbstack/") && (name.hasSuffix(".img") || name.hasSuffix(".raw")) {
            return Loc.t("OrbStack 容器/Linux 虚拟磁盘 · 请在 OrbStack 中管理", "OrbStack virtual disk · Manage inside OrbStack")
        }

        // Parallels, UTM, VMware Fusion
        if lower.contains(".pvm/") || name.hasSuffix(".hdd") {
            return Loc.t("Parallels 虚拟机磁盘 · 请在 Parallels Desktop 中压缩或移除", "Parallels VM disk · Manage in Parallels Desktop")
        }
        if lower.contains(".utm/") || (lower.contains("/com.utmapp.utm/") && name.hasSuffix(".qcow2")) {
            return Loc.t("UTM 虚拟机镜像 · 请在 UTM 中管理", "UTM virtual machine image · Manage in UTM")
        }
        if lower.contains(".vmwarevm/") || name.hasSuffix(".vmdk") {
            return Loc.t("VMware Fusion 虚拟机磁盘 · 请在 VMware 中管理", "VMware virtual disk · Manage in VMware Fusion")
        }

        // Local LLM weights (Ollama, LM Studio, HuggingFace, MLX)
        if lower.contains("/.ollama/models/blobs/") {
            return Loc.t("Ollama 本地大模型权重 · 可用 `ollama list` / `ollama rm` 管理", "Ollama local LLM weight blob · Manage via `ollama rm`")
        }
        if lower.contains("/.cache/huggingface/hub/") {
            return Loc.t("HuggingFace 本地模型缓存", "HuggingFace local model cache")
        }
        if lower.contains("/.lmstudio/models/") || name.hasSuffix(".gguf") {
            return Loc.t("本地大模型权重文件 (GGUF / LM Studio)", "Local LLM model weights (GGUF / LM Studio)")
        }

        // iOS Device Backups
        if lower.contains("/library/application support/mobilesync/backup/") {
            return Loc.t("iPhone / iPad 本地备份 · 请在访达连接设备后管理，勿直接删单文件", "iPhone/iPad backup · Manage via Finder device settings")
        }

        // Xcode Simulator runtime volumes & disk images
        if lower.contains("/library/developer/coresimulator/") && (name.hasSuffix(".dmg") || name.hasSuffix(". sparseimage")) {
            return Loc.t("Xcode 模拟器系统镜像 · 请在 Xcode → Settings → Components 中管理", "Xcode Simulator runtime image · Manage in Xcode Components")
        }

        // macOS sleepimage & swapfiles
        if fullPath.hasPrefix("/private/var/vm/sleepimage") || fullPath.hasPrefix("/var/vm/sleepimage") {
            return Loc.t("macOS 休眠内存镜像 · 由系统电源管理自动维护", "macOS sleep image · Managed automatically by macOS")
        }
        if fullPath.hasPrefix("/private/var/vm/swapfile") || fullPath.hasPrefix("/var/vm/swapfile") {
            return Loc.t("macOS 虚拟内存交换文件 · 重启或内存压力降低后由系统自动回收", "macOS swap file · Reclaimed automatically by macOS")
        }

        // Photos Library internal originals
        if lower.contains(".photoslibrary/originals/") {
            return Loc.t("系统「照片」图库原片 · 请在「照片」应用中整理删除", "Photos Library original · Delete inside the Photos app")
        }

        return nil
    }
}
