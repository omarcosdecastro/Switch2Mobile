// SPDX-License-Identifier: GPL-3.0-or-later

package org.yuzu.yuzu_emu.homebrew

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import org.yuzu.yuzu_emu.features.DocumentProvider
import org.yuzu.yuzu_emu.getPublicFilesDir
import java.io.DataInputStream
import java.io.File
import java.io.InputStream
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest

internal object HomebrewImport {
    private const val DIRECTORY = "homebrew-games"
    private val digestPattern = Regex("[0-9a-f]{64}")

    fun copies(context: Context): List<File> {
        val dir = File(context.getPublicFilesDir(), DIRECTORY)
        return dir.listFiles().orEmpty().filter { it.isDirectory && it.name.matches(digestPattern) }
            .flatMap { it.listFiles().orEmpty().filter { file -> file.isFile && file.extension == "nro" } }
            .sortedBy { it.name }
    }

    @Synchronized
    fun remove(context: Context, file: File) {
        require(file in copies(context)) { "This imported copy is no longer available." }
        check(file.delete()) { "Could not remove the imported copy." }
        file.parentFile?.delete()
    }

    private fun gameUri(file: File): Uri {
        val tree = DocumentsContract.buildTreeDocumentUri(DocumentProvider.AUTHORITY, "root/$DIRECTORY")
        return DocumentsContract.buildDocumentUriUsingTree(
            tree, "root/$DIRECTORY/${file.parentFile!!.name}/${file.name}"
        )
    }

    fun games(context: Context): List<Uri> = copies(context).map(::gameUri)

    suspend fun verifiedCopy(file: File, expectedDigest: String): Uri? {
        if (!file.isFile || !file.parentFile!!.name.equals(expectedDigest, true)) return null
        val sha = MessageDigest.getInstance("SHA-256")
        try {
            file.inputStream().use { input ->
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    currentCoroutineContext().ensureActive()
                    val count = input.read(buffer)
                    if (count < 0) break
                    sha.update(buffer, 0, count)
                }
            }
        } catch (_: IOException) {
            return null
        }
        return if (sha.digest().hex().equals(expectedDigest, true)) gameUri(file) else null
    }

    suspend fun add(context: Context, input: InputStream, title: String, expectedDigest: String?,
        localSize: Long? = null, progress: (suspend (Long) -> Unit)? = null): Uri {
        val header = ByteArray(128)
        val stream = DataInputStream(input)
        require(stream.readNroHeader(header)) { "Invalid or incomplete NRO header." }
        val imageSize = ByteBuffer.wrap(header).order(ByteOrder.LITTLE_ENDIAN).getInt(24).toLong() and 0xffffffffL
        val limit = localSize ?: NRO_LIMIT.toLong()
        if (localSize == null && imageSize > limit) throw RemoteNroTooLarge()
        require(imageSize in 128L..limit) { "Invalid NRO image size." }

        val dir = File(context.getPublicFilesDir(), DIRECTORY).apply { mkdirs() }
        if (localSize != null) require(localSize <= dir.usableSpace) {
            context.getString(org.yuzu.yuzu_emu.R.string.game_file_space)
        }
        val temporary = File.createTempFile(".import-", ".tmp", dir)
        try {
            val sha = MessageDigest.getInstance("SHA-256")
            var size = header.size.toLong()
            temporary.outputStream().buffered().use { out ->
                out.write(header)
                sha.update(header)
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    currentCoroutineContext().ensureActive()
                    val count = stream.read(buffer)
                    if (count < 0) break
                    size += count
                    if (size > limit) {
                        if (localSize == null) throw RemoteNroTooLarge()
                        error("File size changed during import.")
                    }
                    out.write(buffer, 0, count)
                    sha.update(buffer, 0, count)
                    progress?.invoke(size)
                }
            }
            require(size >= imageSize) { "Incomplete NRO image." }
            require(localSize == null || size == localSize) { "File size changed during import." }
            val hash = sha.digest().hex()
            require(expectedDigest == null || hash.equals(expectedDigest, true)) { "SHA-256 mismatch." }
            val safeName = title.substringBeforeLast(".nro", title)
                .replace(Regex("[^\\p{L}\\p{N} ._-]"), "_").trim(' ', '.').take(55).ifBlank { "Homebrew" }
            currentCoroutineContext().ensureActive()
            return synchronized(this) {
                val folder = File(dir, hash).apply {
                    check(isDirectory || mkdirs()) { "Could not create the game directory." }
                }
                val file = folder.listFiles().orEmpty().firstOrNull { it.isFile && it.extension == "nro" }
                    ?: File(folder, "$safeName.nro")
                // A previous copy can be truncated. Commit the verified bytes at the same URI.
                check(temporary.renameTo(file)) { "Could not save the homebrew." }
                gameUri(file)
            }
        } finally {
            temporary.delete()
        }
    }

    private fun DataInputStream.readNroHeader(header: ByteArray): Boolean {
        try {
            readFully(header)
        } catch (_: java.io.EOFException) {
            return false
        }
        return header.copyOfRange(16, 20).contentEquals("NRO0".toByteArray())
    }
}
