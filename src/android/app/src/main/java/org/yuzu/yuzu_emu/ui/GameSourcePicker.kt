// SPDX-License-Identifier: GPL-3.0-or-later

package org.yuzu.yuzu_emu.ui

import android.app.Activity
import android.content.Intent
import android.net.Uri
import androidx.activity.result.contract.ActivityResultContracts
import androidx.fragment.app.Fragment
import androidx.lifecycle.lifecycleScope
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.yuzu.yuzu_emu.R
import org.yuzu.yuzu_emu.homebrew.HomebrewActivity
import org.yuzu.yuzu_emu.model.GamesViewModel
import org.yuzu.yuzu_emu.utils.LocalGameFile

internal class GameSourcePicker(
    private val fragment: Fragment,
    gamesViewModel: () -> GamesViewModel,
    onFilePickerFinished: () -> Unit,
    onFolderSelected: (Uri) -> Unit
) {
    private val catalog = fragment.registerForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { result ->
        if (result.resultCode == Activity.RESULT_OK) {
            fragment.lifecycleScope.launch {
                val games = gamesViewModel()
                games.isReloading.first { !it }
                games.reloadGames(true)
            }
        }
    }

    private val file = fragment.registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        val owner = fragment.viewLifecycleOwnerLiveData.value
        if (uri == null || owner == null) {
            onFilePickerFinished()
            return@registerForActivityResult
        }
        owner.lifecycleScope.launch {
            val context = fragment.requireContext()
            try {
                gamesViewModel().isReloading.first { !it }
                val game = withContext(Dispatchers.IO) { LocalGameFile.inspect(context, uri) }
                LocalGameFile.launch(context, game)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                MaterialAlertDialogBuilder(context)
                    .setTitle(R.string.game_file_error)
                    .setMessage(e.localizedMessage)
                    .setPositiveButton(android.R.string.ok, null)
                    .show()
            } finally {
                onFilePickerFinished()
            }
        }
    }

    private val folder = fragment.registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
        if (uri != null) onFolderSelected(uri)
    }

    fun openFile() = file.launch(arrayOf("*/*"))

    fun openCatalog() = catalog.launch(Intent(fragment.requireContext(), HomebrewActivity::class.java))

    fun openFolder() = folder.launch(null)
}
