// SPDX-License-Identifier: GPL-3.0-or-later

package org.yuzu.yuzu_emu.homebrew

import android.content.Context
import android.util.AtomicFile
import kotlinx.serialization.json.*
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.net.URI
import java.security.MessageDigest
import javax.net.ssl.HttpsURLConnection
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive

internal const val DEFAULT_CATALOG = "https://raw.githubusercontent.com/omarcosdecastro/Switch2Mobile/mobile/library/catalog.json"
internal const val FEED_LIMIT = 256 * 1024
internal const val NRO_LIMIT = 256 * 1024 * 1024
internal const val ARCHIVE_LIMIT = 64 * 1024 * 1024

internal data class CatalogArchive(val member: String, val sha256: String)
internal data class CatalogGame(val title: String, val url: String, val sha256: String?,
    val license: String?, val source: String?, val compatibility: String?, val size: Long?,
    val archive: CatalogArchive?)

internal fun httpsUri(value: String): URI {
    require(value.length <= 8192) { "Enter an absolute HTTPS URL." }
    val uri = runCatching { URI(value) }.getOrNull()
    require(uri != null && uri.scheme.equals("https", true) &&
        !uri.host.isNullOrBlank() && uri.rawUserInfo == null && uri.rawFragment == null &&
        (uri.port == -1 || uri.port in 1..65535)) { "Enter an absolute HTTPS URL." }
    return uri
}

internal class RemoteNroTooLarge : IllegalArgumentException("NRO exceeds the 256 MiB download limit.")

internal suspend fun <T> download(url: String, limit: Int, read: suspend (InputStream) -> T): T {
    var uri = httpsUri(url)
    repeat(6) {
        currentCoroutineContext().ensureActive()
        val connection = uri.toURL().openConnection() as HttpsURLConnection
        try {
            connection.instanceFollowRedirects = false
            connection.connectTimeout = 15000
            connection.readTimeout = 20000
            when (val status = connection.responseCode) {
                301, 302, 303, 307, 308 -> {
                    val location = requireNotNull(connection.getHeaderField("Location")) { "Missing redirect URL." }
                    uri = httpsUri(uri.resolve(location).toString())
                }
                200 -> {
                    if (connection.contentLengthLong > limit) {
                        if (limit == NRO_LIMIT) throw RemoteNroTooLarge()
                        if (limit == ARCHIVE_LIMIT) error("Archive exceeds the 64 MiB download limit.")
                        error("Catalog exceeds 256 KiB.")
                    }
                    return connection.inputStream.use { read(it) }
                }
                else -> error("Download failed (HTTP $status).")
            }
        } finally {
            connection.disconnect()
        }
    }
    error("Too many redirects.")
}

private data class Catalog(val revision: Long, val games: List<CatalogGame>)

private fun parseCatalog(bytes: ByteArray): Catalog {
    require(bytes.size <= FEED_LIMIT) { "Catalog exceeds 256 KiB." }
    val root = Json.parseToJsonElement(bytes.decodeToString(throwOnInvalidSequence = true)).jsonObject
    require(root["version"].toString() == "1") { "Unsupported catalog version." }
    val games = root["games"] as? JsonArray ?: error("Missing games list.")
    val archives = root["archives"]?.let { it as? JsonArray ?: error("Invalid archives list.") }.orEmpty()
    require(games.size + archives.size <= 200) { "A catalog can contain up to 200 games." }
    fun number(value: JsonElement, range: LongRange, label: String): Long {
        val integer = (value as? JsonPrimitive)?.takeUnless { it.isString }?.content?.toLongOrNull()
        require(integer != null && integer in range) { "Invalid $label." }
        return integer
    }
    val revision = root["revision"]?.let { number(it, 0L..Long.MAX_VALUE, "catalog revision") } ?: 0L
    val hash = Regex("[a-fA-F0-9]{64}")
    val entries = (games + archives).mapIndexed { index, element ->
        val entry = element.jsonObject
        fun field(key: String): String? {
            val value = entry[key] ?: return null
            require(value is JsonPrimitive && value.isString && value.content.isNotBlank()) {
                "Entry ${index + 1} has an invalid $key."
            }
            return value.content.trim()
        }
        val url = requireNotNull(field("url")) { "Missing game URL." }
        httpsUri(url)
        val digest = field("sha256")
        require(digest == null || digest.matches(hash)) { "Invalid SHA-256." }
        val source = field("source")?.also { httpsUri(it) }
        val archive = if (index < games.size) {
            require("archive_entry" !in entry && "archive_sha256" !in entry) {
                "Archive entries belong in the archives list."
            }
            null
        } else {
            val member = requireNotNull(field("archive_entry")) { "Missing archive entry." }
            val archiveDigest = requireNotNull(field("archive_sha256")) { "Missing archive SHA-256." }
            require(digest != null && archiveDigest.matches(hash)) { "Invalid archive or NRO SHA-256." }
            require(member.length <= 512 && member.endsWith(".nro", true) &&
                member.none { it == '\\' || it.isISOControl() } &&
                member.split('/').all { it.isNotEmpty() && it != "." && it != ".." }) {
                "Invalid NRO archive entry."
            }
            CatalogArchive(member, archiveDigest)
        }
        val sizeLimit = if (archive == null) NRO_LIMIT else ARCHIVE_LIMIT
        val size = entry["size"]?.let { number(it, 128L..sizeLimit.toLong(), "download size") }
        CatalogGame(requireNotNull(field("title")) { "Missing game title." }, url, digest,
            field("license"), source, field("compatibility"), size, archive)
    }
    return Catalog(revision, entries)
}

internal suspend fun readCatalog(input: InputStream): ByteArray {
    val output = ByteArrayOutputStream()
    val buffer = ByteArray(8192)
    while (true) {
        currentCoroutineContext().ensureActive()
        val count = input.read(buffer)
        if (count < 0) break
        require(output.size() + count <= FEED_LIMIT) { "Catalog exceeds 256 KiB." }
        output.write(buffer, 0, count)
    }
    return output.toByteArray()
}

internal class CatalogSources(private val context: Context) {
    private companion object {
        // Activity recreation can leave multiple readers and writers sharing one AtomicFile.
        val storageLock = Any()
    }

    private val prefs = context.getSharedPreferences("homebrew_sources", Context.MODE_PRIVATE)
    fun sources() = prefs.all.keys.filter { it != DEFAULT_CATALOG }.sortedBy { name(it) }
    fun name(key: String) = prefs.getString(key, key) ?: key

    private fun file(key: String): AtomicFile {
        val hash = MessageDigest.getInstance("SHA-256").digest(key.toByteArray()).hex()
        return AtomicFile(File(context.filesDir, "catalog-$hash.json"))
    }

    fun remove(key: String) = synchronized(storageLock) {
        require(key != DEFAULT_CATALOG)
        file(key).delete()
        prefs.edit().remove(key).apply()
    }

    fun load(key: String): List<CatalogGame> = synchronized(storageLock) {
        if (key == DEFAULT_CATALOG) currentOfficialCatalog().games
        else parseCatalog(file(key).readFully()).games
    }

    private fun currentOfficialCatalog(): Catalog {
        val bundled = context.assets.open("catalog.json").use { parseCatalog(it.readBytes()) }
        val saved = runCatching { parseCatalog(file(DEFAULT_CATALOG).readFully()) }.getOrNull()
        return if (saved != null && saved.revision >= bundled.revision) saved else bundled
    }

    fun save(key: String, label: String, bytes: ByteArray): List<CatalogGame> = synchronized(storageLock) {
        val downloaded = parseCatalog(bytes)
        if (key == DEFAULT_CATALOG) {
            val current = currentOfficialCatalog()
            if (downloaded.revision < current.revision) return current.games
        }
        val cache = file(key)
        val out = cache.startWrite()
        try {
            out.write(bytes)
            cache.finishWrite(out)
        } catch (e: Exception) {
            cache.failWrite(out)
            throw e
        }
        prefs.edit().putString(key, label).apply()
        downloaded.games
    }
}

internal fun ByteArray.hex() = joinToString("") { "%02x".format(it) }
