package com.finesoldatik.anishka

import android.annotation.TargetApi
import android.database.Cursor
import android.database.MatrixCursor
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.provider.DocumentsContract.Root
import android.provider.DocumentsProvider
import java.io.File
import java.io.FileNotFoundException

/** Only user-facing documents, never private settings such as source trust. */
class AppDocumentsProvider : DocumentsProvider() {
    companion object {
        const val ROOT_ID = "files"
        private val sourcePackage = Regex("sources/[a-z0-9][a-z0-9._-]{0,63}")
        private val scriptName = Regex("[a-zA-Z0-9_-][a-zA-Z0-9._-]{0,123}\\.js")
        private val libraryFile = Regex("library/(favorites|watching|completed|planned|anime/[1-9][0-9]*)\\.json")

        fun isAppFolder(relative: String): Boolean = when (relative) {
            "", "themes", "sources", "library", "library/anime" -> true
            else -> sourcePackage.matches(relative)
        }

        private fun isSourceFile(relative: String): Boolean {
            val name = relative.substringAfterLast('/')
            return sourcePackage.matches(relative.substringBeforeLast('/')) &&
                (name == "manifest.json" || scriptName.matches(name))
        }

        private val ROOT_COLUMNS = arrayOf(
            Root.COLUMN_ROOT_ID, Root.COLUMN_DOCUMENT_ID, Root.COLUMN_TITLE,
            Root.COLUMN_FLAGS, Root.COLUMN_ICON, Root.COLUMN_MIME_TYPES,
        )
        private val DOCUMENT_COLUMNS = arrayOf(
            Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_MIME_TYPE, Document.COLUMN_FLAGS,
            Document.COLUMN_SIZE, Document.COLUMN_LAST_MODIFIED,
        )
    }

    private val root: File get() = requireNotNull(context).filesDir.canonicalFile
    private val authority: String get() = "${requireNotNull(context).packageName}.documents"

    override fun onCreate() = true

    override fun queryRoots(projection: Array<out String>?): Cursor =
        MatrixCursor(projection ?: ROOT_COLUMNS).apply {
            val values = mapOf<String, Any?>(
                Root.COLUMN_ROOT_ID to ROOT_ID,
                Root.COLUMN_DOCUMENT_ID to ROOT_ID,
                Root.COLUMN_TITLE to "анишка",
                Root.COLUMN_FLAGS to (Root.FLAG_LOCAL_ONLY or
                    Root.FLAG_SUPPORTS_CREATE or Root.FLAG_SUPPORTS_IS_CHILD),
                Root.COLUMN_ICON to R.mipmap.ic_launcher,
                Root.COLUMN_MIME_TYPES to "application/json\ntext/css\ntext/javascript",
            )
            addRow(columnNames.map { values[it] }.toTypedArray())
        }

    override fun queryDocument(documentId: String, projection: Array<out String>?): Cursor =
        MatrixCursor(projection ?: DOCUMENT_COLUMNS).apply {
            includeDocument(this, documentId, fileFor(documentId))
        }

    override fun queryChildDocuments(
        parentDocumentId: String,
        projection: Array<out String>?,
        sortOrder: String?,
    ): Cursor = MatrixCursor(projection ?: DOCUMENT_COLUMNS).apply {
        val parent = fileFor(parentDocumentId)
        if (!parent.isDirectory) throw FileNotFoundException("Not a directory")
        parent.listFiles()?.sortedBy { it.name }?.forEach { file ->
            val id = "$parentDocumentId/${file.name}"
            // Never expose unrelated private files or symlinks outside this root.
            val visible = try { fileFor(id) } catch (_: FileNotFoundException) { null }
            if (visible != null) includeDocument(this, id, visible)
        }
        setNotificationUri(requireNotNull(context).contentResolver,
            DocumentsContract.buildChildDocumentsUri(authority, parentDocumentId))
    }

    override fun getDocumentType(documentId: String): String = mimeType(fileFor(documentId))

    override fun openDocument(
        documentId: String,
        mode: String,
        signal: CancellationSignal?,
    ): ParcelFileDescriptor {
        signal?.throwIfCanceled()
        val file = fileFor(documentId)
        if (!file.isFile) throw FileNotFoundException("Not a file")
        if ('w' in mode && documentId.startsWith("$ROOT_ID/library/")) {
            throw FileNotFoundException("Library documents are read-only")
        }
        val access = ParcelFileDescriptor.parseMode(mode)
        return if ('w' in mode) {
            ParcelFileDescriptor.open(file, access, Handler(Looper.getMainLooper())) {
                notifyChildren(documentId.substringBeforeLast('/'))
            }
        } else {
            ParcelFileDescriptor.open(file, access)
        }
    }

    override fun createDocument(
        parentDocumentId: String,
        mimeType: String,
        displayName: String,
    ): String {
        if ('/' in displayName || '\\' in displayName || displayName.startsWith('.')) {
            throw FileNotFoundException("Invalid document name")
        }
        val parent = fileFor(parentDocumentId)
        val directory = mimeType == Document.MIME_TYPE_DIR
        if (parentDocumentId.startsWith("$ROOT_ID/sources")) {
            val id = "$parentDocumentId/$displayName"
            val relative = id.removePrefix("$ROOT_ID/")
            if (directory && !sourcePackage.matches(relative) ||
                !directory && !isSourceFile(relative)) {
                throw FileNotFoundException("Invalid source package document")
            }
            val file = fileFor(id, mustExist = false)
            if (!(if (directory) file.mkdir() else file.createNewFile())) {
                throw FileNotFoundException("Could not create source document")
            }
            notifyChildren(parentDocumentId)
            return id
        }
        if (parentDocumentId != "$ROOT_ID/themes" || directory) {
            throw FileNotFoundException("Cannot create a document here")
        }
        val name = if (displayName.endsWith(".css", ignoreCase = true)) {
            displayName
        } else {
            "$displayName.css"
        }
        var candidate = name
        var suffix = 1
        while (File(parent, candidate).exists()) {
            candidate = "${name.dropLast(4)} (${suffix++}).css"
        }
        val id = "$parentDocumentId/$candidate"
        if (!fileFor(id, mustExist = false).createNewFile()) {
            throw FileNotFoundException("Could not create theme")
        }
        notifyChildren(parentDocumentId)
        return id
    }

    override fun deleteDocument(documentId: String) {
        val file = fileFor(documentId)
        val relative = documentId.removePrefix("$ROOT_ID/")
        val removable = relative.startsWith("themes/") || isSourceFile(relative) ||
            sourcePackage.matches(relative)
        if (!removable || !file.delete()) {
            throw FileNotFoundException("Could not delete document")
        }
        revokeDocumentPermission(documentId)
        notifyChildren(documentId.substringBeforeLast('/'))
    }

    override fun isChildDocument(parentDocumentId: String, documentId: String): Boolean =
        try {
            val parent = fileFor(parentDocumentId)
            val child = fileFor(documentId)
            child.path.startsWith(parent.path + File.separator)
        } catch (_: FileNotFoundException) {
            false
        }

    @TargetApi(26)
    override fun findDocumentPath(
        parentDocumentId: String?,
        childDocumentId: String,
    ): DocumentsContract.Path {
        fileFor(childDocumentId)
        val parent = parentDocumentId ?: ROOT_ID
        if (parent != childDocumentId && !isChildDocument(parent, childDocumentId)) {
            throw FileNotFoundException("Document is outside parent")
        }
        val path = mutableListOf(parent)
        var id = parent
        childDocumentId.removePrefix(parent).trimStart('/').split('/')
            .filter { it.isNotEmpty() }.forEach {
                id += "/$it"
                path.add(id)
            }
        return DocumentsContract.Path(if (parentDocumentId == null) ROOT_ID else null, path)
    }

    private fun fileFor(documentId: String, mustExist: Boolean = true): File {
        val relative = when {
            documentId == ROOT_ID -> ""
            documentId.startsWith("$ROOT_ID/") -> documentId.removePrefix("$ROOT_ID/")
            else -> throw FileNotFoundException("Unknown root")
        }
        val themeName = relative.removePrefix("themes/")
        val allowed = isAppFolder(relative) || relative == "config.json" ||
            relative == "config.json.bak" || libraryFile.matches(relative) || isSourceFile(relative) ||
            (relative.startsWith("themes/") && '/' !in themeName && '\\' !in themeName &&
                !themeName.startsWith('.') && themeName.endsWith(".css", ignoreCase = true))
        if (!allowed) throw FileNotFoundException("Not an app document")
        val file = if (relative.isEmpty()) root else File(root, relative)
        if (file.canonicalFile != file) {
            throw FileNotFoundException("Document is outside app storage")
        }
        if (mustExist && !(if (isAppFolder(relative)) file.isDirectory else file.isFile)) {
            throw FileNotFoundException("Missing document")
        }
        return file
    }

    private fun includeDocument(cursor: MatrixCursor, id: String, file: File) {
        val relative = id.removePrefix("$ROOT_ID/")
        val flags = when {
            relative == "themes" || relative == "sources" -> Document.FLAG_DIR_SUPPORTS_CREATE
            sourcePackage.matches(relative) -> Document.FLAG_DIR_SUPPORTS_CREATE or
                (if (file.list()?.isEmpty() == true) Document.FLAG_SUPPORTS_DELETE else 0)
            file.isDirectory || libraryFile.matches(relative) -> 0
            relative.startsWith("themes/") || isSourceFile(relative) ->
                Document.FLAG_SUPPORTS_WRITE or Document.FLAG_SUPPORTS_DELETE
            else -> Document.FLAG_SUPPORTS_WRITE
        }
        val values = mapOf<String, Any?>(
            Document.COLUMN_DOCUMENT_ID to id,
            Document.COLUMN_DISPLAY_NAME to if (id == ROOT_ID) "анишка" else file.name,
            Document.COLUMN_MIME_TYPE to mimeType(file),
            Document.COLUMN_FLAGS to flags,
            Document.COLUMN_SIZE to if (file.isDirectory) null else file.length(),
            Document.COLUMN_LAST_MODIFIED to file.lastModified(),
        )
        cursor.addRow(cursor.columnNames.map { values[it] }.toTypedArray())
    }

    private fun mimeType(file: File): String = when {
        file.isDirectory -> Document.MIME_TYPE_DIR
        file.extension.equals("css", ignoreCase = true) -> "text/css"
        file.extension == "js" -> "text/javascript"
        else -> "application/json"
    }

    private fun notifyChildren(documentId: String) {
        requireNotNull(context).contentResolver.notifyChange(
            DocumentsContract.buildChildDocumentsUri(authority, documentId), null,
        )
    }
}
