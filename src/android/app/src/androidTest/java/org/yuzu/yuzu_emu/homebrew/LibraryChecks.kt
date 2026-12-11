// SPDX-License-Identifier: GPL-3.0-or-later

package org.yuzu.yuzu_emu.homebrew

import android.app.Activity
import android.app.Instrumentation
import android.content.Context
import android.content.ContextWrapper
import android.os.Bundle
import android.provider.DocumentsContract
import android.util.Log
import java.io.ByteArrayInputStream
import java.io.File
import java.io.FileNotFoundException
import java.security.MessageDigest
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.cancel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.yuzu.yuzu_emu.features.DocumentProvider
import org.yuzu.yuzu_emu.getPublicFilesDir
import org.yuzu.yuzu_emu.utils.GameMetadata

/** Runs in the target process. All fixtures live in a unique directory owned by this run. */
class LibraryChecks : Instrumentation() {
    override fun onCreate(arguments: Bundle?) {
        super.onCreate(arguments)
        start()
    }

    override fun onStart() {
        val results = Bundle()
        val root = File(targetContext.getPublicFilesDir(), "library-test-${UUID.randomUUID()}")
        val fixture = object : ContextWrapper(targetContext) {
            override fun getFilesDir() = root
            override fun getExternalFilesDir(type: String?) = root
            override fun getSharedPreferences(name: String, mode: Int) =
                targetContext.getSharedPreferences(root.name, mode)
        }
        val report = StringBuilder()
        val outcome = runCatching {
            // Instrumentation starts before Application.onCreate finishes loading the JNI library.
            runOnMainSync { }
            check(root.mkdir())
            val nro = fixture.assets.open("mobile-smoke.nro").use { it.readBytes() }
            try {
                runBlocking {
                    checkCatalog(fixture)
                    report.appendLine("PASS catalog bounds, invalid inputs, rollback and concurrent updates")
                    checkImports(fixture, nro)
                    report.appendLine("PASS digest, cancellation, repair and duplicate import")
                    checkDocuments(root)
                    report.appendLine("PASS copy, move, rename and collisions")
                    checkMetadata(root, nro)
                    report.appendLine("PASS truncated NRO rejection and concurrent native metadata reads")
                }
            } finally {
                targetContext.deleteSharedPreferences(root.name)
                check(root.deleteRecursively())
            }
        }
        outcome.exceptionOrNull()?.let { report.appendLine(Log.getStackTraceString(it)) }
        results.putString(REPORT_KEY_STREAMRESULT, report.toString())
        finish(if (outcome.isSuccess) Activity.RESULT_OK else Activity.RESULT_CANCELED, results)
    }

    private suspend fun checkCatalog(context: Context) {
        val sources = CatalogSources(context)
        val game = """{"title":"Test","url":"https://example.org/game.nro"}"""
        fun feed(revision: String, entry: String = game) =
            """{"version":1,"revision":$revision,"games":[$entry]}""".toByteArray()
        val key = "test"
        val catalog = sources.save(key, key, feed("1"))
        val bad = listOf(
            byteArrayOf(), byteArrayOf(0xff.toByte()), ByteArray(FEED_LIMIT + 1),
            feed("-1"), feed("true"), feed("1.5"), feed("9223372036854775808"),
            feed("1", game.replace("Test", " ")), feed("1", game.replace("https:", "http:")),
            feed("1", game.replace(".org/", ".org:65536/")), feed("1", game.replace("nro", "nro#x")),
            feed("1", game.replace("{", """{"size":1,""")), feed("1", List(201) { game }.joinToString())
        )
        bad.forEach {
            check(runCatching { sources.save(key, key, it) }.isFailure)
            check(sources.load(key) == catalog)
        }
        val latest = feed(Long.MAX_VALUE.toString(), game.replace("Test", "Newest"))
        coroutineScope {
            for (data in listOf(latest, feed("0"), feed("1"))) {
                launch(Dispatchers.IO) { CatalogSources(context).save(DEFAULT_CATALOG, "Test", data) }
            }
        }
        check(sources.load(DEFAULT_CATALOG).single().title == "Newest")
        sources.remove(key)
        check(key !in sources.sources())
    }

    private suspend fun checkImports(context: Context, nro: ByteArray) {
        val hash = MessageDigest.getInstance("SHA-256").digest(nro).hex()
        val uri = HomebrewImport.add(context, nro.inputStream(), "First", hash)
        val copy = HomebrewImport.copies(context).single()
        check(HomebrewImport.verifiedCopy(copy, hash) == uri)
        copy.writeText("broken")
        check(HomebrewImport.verifiedCopy(copy, hash) == null)
        for (bytes in listOf(byteArrayOf(), nro.copyOf(128), nro + 1.toByte())) {
            check(runCatching { HomebrewImport.add(context, bytes.inputStream(), "Bad", hash) }.isFailure)
            check(copy.readText() == "broken")
        }
        coroutineScope {
            val job = launch {
                val stream = object : ByteArrayInputStream(nro) {
                    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
                        if (pos >= 128) cancel()
                        return super.read(buffer, offset, length)
                    }
                }
                HomebrewImport.add(context, stream, "Interrupted", hash)
            }
            job.join()
            check(job.isCancelled)
        }
        check(copy.readText() == "broken")
        check(copy.parentFile!!.parentFile!!.listFiles()!!.none { it.name.endsWith(".tmp") })
        check(HomebrewImport.add(context, nro.inputStream(), "Second", hash) == uri)
        check(HomebrewImport.copies(context).single().readBytes().contentEquals(nro))
        HomebrewImport.remove(context, copy)
        check(HomebrewImport.copies(context).isEmpty())
    }

    private fun checkDocuments(root: File) {
        val provider = DocumentProvider()
        val parent = "root/${root.name}"
        val sub = provider.createDocument(parent, DocumentsContract.Document.MIME_TYPE_DIR, "Folder")
        val first = provider.createDocument(parent, "text/plain", "Save")
        File(root, "Save").writeText("original")
        val copy = provider.copyDocument(first, parent)
        check(copy == "$parent/Save (1)")
        val moved = provider.moveDocument(copy, parent, sub)
        check(provider.isChildDocument(sub, moved))
        check(!provider.isChildDocument(sub, first))
        val other = provider.createDocument(parent, "text/plain", "Other")
        check(provider.renameDocument(other, "Save") == "$parent/Save (1)")
        check(File(root, "Save").readText() == "original")
        check(File(root, "Folder/Save (1)").readText() == "original")
        for (bad in listOf("", " ", ".", "..", "nested/file")) {
            val error = runCatching { provider.renameDocument(first, bad) }.exceptionOrNull()
            check(error is FileNotFoundException)
        }
    }

    private suspend fun checkMetadata(root: File, nro: ByteArray) {
        val file = File(root, "diagnostic.nro")
        val uri = DocumentsContract.buildDocumentUri(
            DocumentProvider.AUTHORITY, "root/${root.name}/${file.name}"
        ).toString()
        file.writeBytes(nro.copyOf(128))
        check(!GameMetadata.getIsValid(uri, true))
        file.writeBytes(nro)
        check(GameMetadata.getIsValid(uri, true))
        val title = GameMetadata.getTitle(uri)
        check(title == "Switch2Mobile CPU Smoke")
        coroutineScope {
            repeat(3) {
                launch(Dispatchers.IO) {
                    repeat(24) {
                        check(GameMetadata.getTitle(uri) == title)
                        GameMetadata.getIcon(uri)
                    }
                }
            }
            launch(Dispatchers.IO) {
                repeat(24) {
                    GameMetadata.resetMetadata()
                    check(GameMetadata.getIsValid(uri, true))
                }
            }
        }
        GameMetadata.resetMetadata()
    }
}
