// SPDX-License-Identifier: GPL-3.0-or-later

package org.yuzu.yuzu_emu.homebrew

import android.content.Context
import java.io.File
import java.security.MessageDigest
import java.util.zip.ZipFile
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive

internal suspend fun importHomebrewArchive(
    context: Context, url: String, title: String, digest: String, archive: CatalogArchive,
    progress: (suspend (Long) -> Unit)?
) {
    val file = File.createTempFile("homebrew-", ".zip", context.cacheDir)
    try {
        val sha = MessageDigest.getInstance("SHA-256")
        download(url, ARCHIVE_LIMIT) { input ->
            file.outputStream().buffered().use { output ->
                val buffer = ByteArray(64 * 1024)
                var size = 0L
                while (true) {
                    currentCoroutineContext().ensureActive()
                    val count = input.read(buffer)
                    if (count < 0) break
                    size += count
                    require(size <= ARCHIVE_LIMIT) { "Archive exceeds the 64 MiB download limit." }
                    sha.update(buffer, 0, count)
                    output.write(buffer, 0, count)
                    progress?.invoke(size)
                }
            }
        }
        require(sha.digest().hex().equals(archive.sha256, true)) { "Archive SHA-256 mismatch." }
        ZipFile(file).use { zip ->
            require(zip.size() <= 256) { "Archive contains too many entries." }
            val member = zip.entries().asSequence().singleOrNull { it.name == archive.member }
            require(member != null && !member.isDirectory && member.size in 128L..NRO_LIMIT.toLong()) {
                "Archive does not contain the expected NRO."
            }
            zip.getInputStream(member).use { HomebrewImport.add(context, it, title, digest, member.size) }
        }
    } finally {
        file.delete()
    }
}
