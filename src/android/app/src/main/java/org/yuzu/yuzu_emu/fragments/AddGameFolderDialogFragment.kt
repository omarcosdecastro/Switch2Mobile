// SPDX-FileCopyrightText: Copyright 2025 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

// SPDX-FileCopyrightText: 2025 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

package org.yuzu.yuzu_emu.fragments

import android.app.Dialog
import android.content.DialogInterface
import android.net.Uri
import android.os.Bundle
import androidx.fragment.app.DialogFragment
import androidx.fragment.app.activityViewModels
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import org.yuzu.yuzu_emu.R
import org.yuzu.yuzu_emu.databinding.DialogAddFolderBinding
import org.yuzu.yuzu_emu.model.GameDir
import org.yuzu.yuzu_emu.model.GamesViewModel
import org.yuzu.yuzu_emu.model.HomeViewModel

class AddGameFolderDialogFragment : DialogFragment() {
    private val homeViewModel: HomeViewModel by activityViewModels()
    private val gamesViewModel: GamesViewModel by activityViewModels()

    override fun onCreateDialog(savedInstanceState: Bundle?): Dialog {
        val folderUriString = arguments?.getString(FOLDER_URI_STRING)?.takeUnless { it.isBlank() }
            ?: return MaterialAlertDialogBuilder(requireContext())
                .setTitle(R.string.add_game_folder)
                .setMessage(R.string.add_games_warning_description)
                .setPositiveButton(android.R.string.ok, null)
                .create()
        val binding = DialogAddFolderBinding.inflate(layoutInflater)
        binding.path.text = Uri.parse(folderUriString).path

        return MaterialAlertDialogBuilder(requireContext())
            .setTitle(R.string.add_game_folder)
            .setPositiveButton(android.R.string.ok) { _: DialogInterface, _: Int ->
                val newGameDir = GameDir(folderUriString, binding.deepScanSwitch.isChecked)
                val calledFromGameFragment = requireArguments().getBoolean(
                    "calledFromGameFragment",
                    false
                )
                val home = homeViewModel
                gamesViewModel.addFolder(newGameDir, calledFromGameFragment).invokeOnCompletion { failure ->
                    if (failure == null) {
                        home.setGamesDirSelected(true)
                    }
                }
            }
            .setNegativeButton(android.R.string.cancel, null)
            .setView(binding.root)
            .create()
    }

    companion object {
        const val TAG = "AddGameFolderDialogFragment"

        private const val FOLDER_URI_STRING = "FolderUriString"

        fun newInstance(folderUriString: String, calledFromGameFragment: Boolean): AddGameFolderDialogFragment {
            val args = Bundle()
            args.putString(FOLDER_URI_STRING, folderUriString)
            args.putBoolean("calledFromGameFragment", calledFromGameFragment)
            val fragment = AddGameFolderDialogFragment()
            fragment.arguments = args
            return fragment
        }
    }
}
