// SPDX-License-Identifier: GPL-3.0-or-later

package org.yuzu.yuzu_emu.homebrew

import android.app.Activity
import android.content.Context
import android.net.Uri
import android.os.Bundle
import android.text.InputType
import android.text.format.Formatter
import android.view.View
import android.widget.ArrayAdapter
import android.widget.EditText
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.core.view.WindowCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.widget.doAfterTextChanged
import androidx.lifecycle.lifecycleScope
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import org.yuzu.yuzu_emu.R
import org.yuzu.yuzu_emu.YuzuApplication
import org.yuzu.yuzu_emu.databinding.ActivityHomebrewBinding
import org.yuzu.yuzu_emu.utils.LocalGameFile
import org.yuzu.yuzu_emu.utils.FileUtil
import org.yuzu.yuzu_emu.utils.ThemeHelper
import java.io.File

class HomebrewActivity : AppCompatActivity() {
    private lateinit var binding: ActivityHomebrewBinding
    private lateinit var sources: CatalogSources
    private var selected = DEFAULT_CATALOG
    private var busy = false
    private var games = emptyList<CatalogGame>()
    private var visibleGames = emptyList<CatalogGame>()
    private var savedCopies = emptyMap<String, File>()
    private val titles by lazy { ArrayAdapter<String>(this, android.R.layout.simple_list_item_1) }
    private val localCatalog = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        uri?.let { importDocument(it, true) }
    }
    private val localGame = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        uri?.let { importDocument(it, false) }
    }

    private val openGameFile = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        uri?.let { work({ LocalGameFile.inspect(this, it) }) { game -> LocalGameFile.launch(this, game) } }
    }

    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(YuzuApplication.applyLanguage(base))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        ThemeHelper.setTheme(this)
        super.onCreate(savedInstanceState)
        binding = ActivityHomebrewBinding.inflate(layoutInflater)
        setContentView(binding.root)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        ViewCompat.setOnApplyWindowInsetsListener(binding.root) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            insets
        }
        binding.toolbar.setNavigationOnClickListener { finish() }
        sources = CatalogSources(applicationContext)
        binding.runDemo.setOnClickListener {
            work({
                val uri = assets.open("mobile-smoke.nro").use {
                    HomebrewImport.add(this, it, "Switch2Mobile CPU Smoke", null)
                }
                LocalGameFile.inspect(this, uri) to copyIndex()
            }) { (game, copies) ->
                savedCopies = copies
                showMatchingGames()
                setResult(Activity.RESULT_OK)
                LocalGameFile.launch(this, game)
            }
        }
        binding.sources.setOnClickListener { showSources() }
        binding.addGame.setOnClickListener {
            choose(R.string.hb_add_game, listOf(getString(R.string.hb_local_nro), getString(R.string.hb_https_nro),
                getString(R.string.hb_manage))) {
                when (it) {
                    0 -> localGame.launch(arrayOf("*/*"))
                    1 -> promptUrl(false)
                    else -> manageCopies()
                }
            }
        }
        binding.gameList.adapter = titles
        binding.search.doAfterTextChanged { showMatchingGames() }
        binding.gameList.setOnItemClickListener { _, _, position, _ ->
            visibleGames.getOrNull(position)?.let { showGame(it) }
        }
        val initial = savedInstanceState?.getString("source") ?: DEFAULT_CATALOG
        work({
            sources.load(initial) to copyIndex()
        }) { (entries, copies) ->
            savedCopies = copies
            showGames(initial, entries)
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putString("source", selected)
        super.onSaveInstanceState(outState)
    }

    private fun choose(title: Int, labels: List<String>, action: (Int) -> Unit) {
        MaterialAlertDialogBuilder(this).setTitle(title).setItems(labels.toTypedArray()) { _, index -> action(index) }
            .setNegativeButton(android.R.string.cancel, null).show()
    }

    private fun sourceName(key: String) =
        if (key == DEFAULT_CATALOG) getString(R.string.hb_builtin) else sources.name(key)

    private fun showSources() {
        val keys = listOf(DEFAULT_CATALOG) + sources.sources()
        val labels = keys.map(::sourceName).toMutableList()
        val actions = keys.map { key -> { work({ sources.load(key) }) { showGames(key, it) } } }.toMutableList()
        fun add(label: Int, action: () -> Unit) {
            labels.add(getString(label))
            actions.add(action)
        }
        add(R.string.hb_open_json) { localCatalog.launch(arrayOf("*/*")) }
        add(R.string.hb_add_url) { promptUrl(true) }
        if (selected.startsWith("https:", true)) add(R.string.hb_refresh) { fetchCatalog(selected) }
        if (selected != DEFAULT_CATALOG) {
            add(R.string.hb_remove_source) {
                confirmRemoval(sourceName(selected), R.string.hb_remove_source_note) {
                    work({ sources.remove(selected); sources.load(DEFAULT_CATALOG) }) { showGames(DEFAULT_CATALOG, it) }
                }
            }
        }
        choose(R.string.hb_sources, labels) { actions[it]() }
    }

    private fun manageCopies() {
        work({ HomebrewImport.copies(this) }) { files ->
            if (files.isEmpty()) {
                Toast.makeText(this, R.string.hb_no_copies, Toast.LENGTH_SHORT).show()
            } else {
                choose(R.string.hb_manage, files.map { it.name }) { index ->
                    val file = files[index]
                    confirmRemoval(file.name, R.string.hb_remove_copy_note) {
                        work({ HomebrewImport.remove(this, file) }) {
                            savedCopies = savedCopies - file.parentFile!!.name
                            showMatchingGames()
                            setResult(Activity.RESULT_OK)
                        }
                    }
                }
            }
        }
    }

    private fun confirmRemoval(title: String, note: Int, action: () -> Unit) {
        MaterialAlertDialogBuilder(this).setTitle(title).setMessage(note)
            .setNegativeButton(android.R.string.cancel, null)
            .setPositiveButton(R.string.hb_remove) { _, _ -> action() }.show()
    }

    private fun showGames(key: String, items: List<CatalogGame>) {
        selected = key
        games = items
        binding.sourceName.text = sourceName(key)
        showMatchingGames()
    }

    private fun showMatchingGames() {
        val query = binding.search.text.toString().trim()
        visibleGames = games.filter { it.title.contains(query, ignoreCase = true) }
        titles.setNotifyOnChange(false)
        titles.clear()
        titles.addAll(visibleGames.map { game ->
            if (savedCopy(game) == null) game.title else getString(R.string.hb_saved_title, game.title)
        })
        titles.notifyDataSetChanged()
        binding.empty.setText(if (games.isEmpty()) R.string.hb_empty else R.string.hb_no_matches)
        binding.empty.visibility = if (visibleGames.isEmpty()) View.VISIBLE else View.GONE
    }

    private fun promptUrl(catalog: Boolean) {
        val input = EditText(this).apply {
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
            setSingleLine()
            hint = "https://"
        }
        val dialog = MaterialAlertDialogBuilder(this).setTitle(if (catalog) R.string.hb_add_url else R.string.hb_https_nro)
            .setView(input).setNegativeButton(android.R.string.cancel, null)
            .setPositiveButton(if (catalog) R.string.hb_open else R.string.hb_download, null).show()
        dialog.getButton(androidx.appcompat.app.AlertDialog.BUTTON_POSITIVE).setOnClickListener {
            val url = input.text.toString().trim()
            val uri = runCatching { httpsUri(url) }.getOrElse {
                input.error = it.message
                return@setOnClickListener
            }
            dialog.dismiss()
            if (catalog) fetchCatalog(url) else fetchGame(url, uri.path.substringAfterLast('/').ifBlank { "Homebrew" }, null)
        }
    }

    private fun fetchCatalog(url: String) {
        work({
            val bytes = download(url, FEED_LIMIT, ::readCatalog)
            sources.save(url, url, bytes)
        }) { showGames(url, it) }
    }

    private fun importDocument(uri: Uri, catalog: Boolean) {
        if (uri.scheme != "content") return
        if (catalog) {
            work({
                val name = FileUtil.getFilename(uri)
                val bytes = requireNotNull(contentResolver.openInputStream(uri)).use { readCatalog(it) }
                sources.save(uri.toString(), name, bytes)
            }) { showGames(uri.toString(), it) }
        } else {
            work({
                val name = FileUtil.getFilename(uri)
                val size = FileUtil.getFileSize(uri.toString())
                require(size >= 128L) { getString(R.string.game_file_invalid) }
                requireNotNull(contentResolver.openInputStream(uri)).use {
                    HomebrewImport.add(this, it, name, null, size, transferProgress(size))
                }
            }, transfer = true) { imported() }
        }
    }

    private fun copyIndex() = HomebrewImport.copies(this).associateBy { it.parentFile!!.name }

    private fun savedCopy(game: CatalogGame) = game.sha256?.let { savedCopies[it.lowercase()] }

    private fun showGame(game: CatalogGame) {
        val copy = savedCopy(game)
        val size = game.size?.let { getString(R.string.hb_download_size, Formatter.formatFileSize(this, it)) }
        val details = listOfNotNull(size, game.compatibility, game.license, game.source, game.url).joinToString("\n\n")
        val dialog = MaterialAlertDialogBuilder(this).setTitle(game.title).setMessage(details)
            .setNegativeButton(android.R.string.cancel, null)
        if (copy == null) {
            dialog.setPositiveButton(R.string.hb_download) { _, _ ->
                fetchGame(game.url, game.title, game.sha256, game.archive, game.size)
            }
        } else {
            dialog.setPositiveButton(R.string.hb_play) { _, _ ->
                work({
                    val uri = HomebrewImport.verifiedCopy(copy, requireNotNull(game.sha256))
                    uri?.let { LocalGameFile.inspect(this, it) }
                }, transfer = true) { local ->
                    if (local != null) {
                        LocalGameFile.launch(this, local)
                    } else {
                        MaterialAlertDialogBuilder(this).setTitle(game.title)
                            .setMessage(R.string.hb_repair_copy)
                            .setPositiveButton(R.string.hb_redownload) { _, _ ->
                                fetchGame(game.url, game.title, game.sha256, game.archive, game.size)
                            }
                            .setNegativeButton(android.R.string.cancel, null).show()
                    }
                }
            }
            dialog.setNeutralButton(R.string.hb_redownload) { _, _ ->
                fetchGame(game.url, game.title, game.sha256, game.archive, game.size)
            }
        }
        dialog.show()
    }

    private fun fetchGame(
        url: String, title: String, digest: String?, archive: CatalogArchive? = null, size: Long? = null
    ) {
        work({
            val progress = transferProgress(size)
            if (archive == null) {
                download(url, NRO_LIMIT) { HomebrewImport.add(this, it, title, digest, progress = progress) }
            } else {
                importHomebrewArchive(this, url, title, requireNotNull(digest), archive, progress)
            }
        }, transfer = true) { imported() }
    }

    private fun transferProgress(size: Long?): (suspend (Long) -> Unit)? {
        if (size == null || size <= 0) return null
        var last = -1
        return { bytes ->
            val percent = (bytes.toDouble() / size * 100).toInt().coerceIn(0, 99)
            if (percent != last) {
                last = percent
                withContext(Dispatchers.Main.immediate) {
                    binding.progress.isIndeterminate = false
                    binding.progress.progress = percent
                }
            }
        }
    }

    private fun imported() {
        Toast.makeText(this, R.string.hb_imported, Toast.LENGTH_LONG).show()
        setResult(Activity.RESULT_OK)
        finish()
    }

    private fun <T> work(action: suspend () -> T, transfer: Boolean = false, complete: (T) -> Unit) {
        if (busy) return
        busy = true
        binding.progress.isIndeterminate = true
        binding.progress.visibility = View.VISIBLE
        binding.runDemo.isEnabled = false
        binding.sources.isEnabled = false
        binding.addGame.isEnabled = false
        binding.gameList.isEnabled = false
        lifecycleScope.launch {
            if (transfer) {
                val operation = coroutineContext[kotlinx.coroutines.Job]
                binding.runDemo.visibility = View.GONE
                binding.cancelTransfer.visibility = View.VISIBLE
                binding.cancelTransfer.isEnabled = true
                binding.cancelTransfer.setOnClickListener {
                    it.isEnabled = false
                    operation?.cancel()
                }
            }
            try {
                complete(withContext(Dispatchers.IO) { action() })
            } catch (canceled: CancellationException) {
                throw canceled
            } catch (e: Exception) {
                coroutineContext.ensureActive()
                MaterialAlertDialogBuilder(this@HomebrewActivity).setTitle(R.string.hb_error)
                    .setMessage(e.localizedMessage.orEmpty().take(300)).setPositiveButton(android.R.string.ok, null)
                    .apply {
                        if (e is RemoteNroTooLarge) {
                            setNeutralButton(R.string.game_open_file) { _, _ -> openGameFile.launch(arrayOf("*/*")) }
                        }
                    }.show()
            } finally {
                busy = false
                binding.progress.visibility = View.GONE
                binding.cancelTransfer.setOnClickListener(null)
                binding.cancelTransfer.visibility = View.GONE
                binding.runDemo.visibility = View.VISIBLE
                binding.runDemo.isEnabled = true
                binding.sources.isEnabled = true
                binding.addGame.isEnabled = true
                binding.gameList.isEnabled = true
            }
        }
    }
}
