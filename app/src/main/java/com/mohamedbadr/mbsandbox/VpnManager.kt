package com.mohamedbadr.mbsandbox

import android.content.Context
import android.net.VpnService
import com.wireguard.android.backend.Backend
import com.wireguard.android.backend.GoBackend
import com.wireguard.android.backend.Tunnel
import com.wireguard.config.Config
import java.io.BufferedReader
import java.io.File

/**
 * WireGuard tunnels from imported .conf files.
 * No provider account, no country list: a country only exists here if a config exists for it.
 */
class VpnManager(private val ctx: Context) {

    private class SimpleTunnel(private val tunnelName: String) : Tunnel {
        override fun getName(): String = tunnelName
        override fun onStateChange(newState: Tunnel.State) {}
    }

    private val backend: Backend by lazy { GoBackend(ctx) }
    private var current: SimpleTunnel? = null

    fun dir(): File = File(ctx.filesDir, "vpn").apply { mkdirs() }

    /** Copy the preloaded configs out of assets once. Missing assets are not an error. */
    fun installBundled() {
        if (!BundledVpnConfigs.ENABLED) return
        val assets = try { ctx.assets.list("")?.filter { it.endsWith(".conf") } ?: emptyList() } catch (e: Exception) { emptyList() }
        for (name in assets) {
            val target = File(dir(), name)
            if (target.exists()) continue
            try {
                ctx.assets.open(name).use { input -> target.outputStream().use { input.copyTo(it) } }
            } catch (e: Exception) {
                // ignore a broken asset, the manual import path still works
            }
        }
    }

    fun configs(): List<File> = dir().listFiles { f -> f.name.endsWith(".conf") }?.sortedBy { it.name } ?: emptyList()

    fun countryOf(file: File): String {
        BundledVpnConfigs.labelFor(BundledVpnConfigs.codeFromFileName(file.name))?.let { return it }
        val peerComment = try {
            file.readLines().firstOrNull { it.trim().startsWith("#") && it.contains("-FREE", true) }
        } catch (e: Exception) { null }
        val cc = peerComment?.substringAfter("#", "")?.trim()?.split("-")?.firstOrNull()?.uppercase()
        BundledVpnConfigs.labelFor(cc)?.let { return it }
        val endpoint = try {
            file.readLines().firstOrNull { it.trim().startsWith("Endpoint", true) }
        } catch (e: Exception) {
            null
        }
        val host = endpoint?.substringAfter("=", "")?.trim()?.substringBefore(":")?.lowercase()
        if (host.isNullOrBlank()) return file.nameWithoutExtension
        val epCode = host.split(".").firstOrNull()?.split("-")?.firstOrNull()?.uppercase()
        return countryName(epCode) ?: host
    }

    fun importConfig(file: File): String? {
        return try {
            val parsed = Config.parse(BufferedReader(file.reader()))
            parsed?.let { cfg ->
                File(dir(), file.name).writeText(file.readText())
                validate(cfg)
            }
        } catch (e: Exception) {
            "الملف مش مقروء كـ WireGuard: ${e.message}"
        }
    }

    private fun validate(cfg: Config): String? =
        if (cfg.peers.isEmpty()) "الملف مفيهوش Peer" else null

    fun vpnConsentIntent(): android.content.Intent? = VpnService.prepare(ctx)

    fun connect(file: File): String? {
        return try {
            val cfg = Config.parse(BufferedReader(file.reader())) ?: return "الملف مش مقروء"
            val tunnel = SimpleTunnel(file.nameWithoutExtension)
            backend.setState(tunnel, Tunnel.State.UP, cfg)
            current = tunnel
            null
        } catch (e: Exception) {
            "الاتصال فشل: ${e.message}"
        }
    }

    fun disconnect(): String? {
        val tunnel = current ?: return "مفيش اتصال شغال"
        return try {
            backend.setState(tunnel, Tunnel.State.DOWN, null)
            current = null
            null
        } catch (e: Exception) {
            "الفصل فشل: ${e.message}"
        }
    }

    fun isUp(): Boolean = current != null

    private fun countryName(code: String?): String? = when (code) {
        "NL" -> "هولندا"; "JP" -> "اليابان"; "RO" -> "رومانيا"; "PL" -> "بولندا"
        "NO" -> "النرويج"; "CH" -> "سويسرا"; "SG" -> "سنغافورة"; "MX" -> "المكسيك"
        "CA" -> "كندا"; "US" -> "الولايات المتحدة"; "DE" -> "ألمانيا"; "GB", "UK" -> "بريطانيا"
        "FR" -> "فرنسا"; "TR" -> "تركيا"; "AE" -> "الإمارات"; "EG" -> "مصر"
        else -> null
    }
}
