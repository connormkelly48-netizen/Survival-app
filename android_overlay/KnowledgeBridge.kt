package io.github.connormkelly48netizen.ark_survival

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.util.concurrent.Executors

/** Stores text-only reference packs in an app-private SQLite database. */
class KnowledgeBridge(private val context: Context, messenger: BinaryMessenger) {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var database: SQLiteDatabase? = null
    init {
        MethodChannel(messenger, "ark/knowledge").setMethodCallHandler { call, result ->
            if (call.method == "openCatalogue") {
                val url = when (call.argument<String>("site")) {
                    "kiwix" -> "https://library.kiwix.org/"
                    "gutenberg" -> "https://www.gutenberg.org/"
                    "wikimedia" -> "https://dumps.wikimedia.org/"
                    "github" -> "https://github.com/connormkelly48-netizen/Survival-app/tree/main/knowledge"
                    else -> null
                }
                try {
                    require(url != null) { "Unknown catalogue." }
                    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                    result.success(null)
                } catch (e: Exception) { result.error("catalogue", e.message, null) }
                return@setMethodCallHandler
            }
            worker.execute {
                try {
                    val db = db()
                    val value: Any? = when (call.method) {
                        "packs" -> rows(db.rawQuery("SELECT p.pack_id,p.title,p.description,p.license,p.installed,COUNT(a.id) AS count FROM packs p LEFT JOIN articles a ON a.pack_id=p.pack_id GROUP BY p.pack_id ORDER BY p.title", null))
                        "categories" -> rows(db.rawQuery("SELECT DISTINCT category FROM articles ORDER BY category", null))
                        "import" -> importPack(db, File(call.argument<String>("path") ?: error("No file.")), call.argument<String>("expectedId"))
                        "search" -> search(db, call.argument<String>("query") ?: "", call.argument<String>("category"), call.argument<String>("pack"), call.argument<Boolean>("saved") ?: false, call.argument<Int>("offset") ?: 0)
                        "retrieve" -> retrieve(db, call.argument<String>("query") ?: "")
                        "article" -> rows(db.rawQuery("SELECT * FROM articles WHERE id=?",arrayOf((call.argument<Int>("id") ?: -1).toString()))).firstOrNull()
                        "bookmark" -> {
                            val v=ContentValues().apply{put("saved",if(call.argument<Boolean>("saved")==true) 1 else 0)}
                            db.update("articles",v,"id=?",arrayOf((call.argument<Int>("id") ?: -1).toString()))
                        }
                        "remove" -> remove(db, call.argument<String>("pack") ?: error("No pack."))
                        else -> { main.post { result.notImplemented() }; return@execute }
                    }
                    main.post { result.success(value) }
                } catch (e: Exception) { main.post { result.error("knowledge", e.message ?: "Reference library operation failed.", null) } }
            }
        }
    }
    private fun db(): SQLiteDatabase {
        database?.let { return it }
        val file=context.getDatabasePath("ark_knowledge_v1.db")
        file.parentFile?.mkdirs()
        val db=SQLiteDatabase.openOrCreateDatabase(file,null)
        db.execSQL("CREATE TABLE IF NOT EXISTS packs (pack_id TEXT PRIMARY KEY,title TEXT NOT NULL,description TEXT NOT NULL,license TEXT NOT NULL,installed TEXT NOT NULL)")
        db.execSQL("CREATE TABLE IF NOT EXISTS articles (id INTEGER PRIMARY KEY AUTOINCREMENT,pack_id TEXT NOT NULL,title TEXT NOT NULL,category TEXT NOT NULL,body TEXT NOT NULL,source TEXT NOT NULL,url TEXT NOT NULL,license TEXT NOT NULL,author TEXT NOT NULL,revision TEXT NOT NULL,saved INTEGER NOT NULL DEFAULT 0)")
        db.execSQL("CREATE INDEX IF NOT EXISTS article_pack ON articles(pack_id)")
        db.execSQL("CREATE INDEX IF NOT EXISTS article_category ON articles(category)")
        db.execSQL("CREATE VIRTUAL TABLE IF NOT EXISTS article_search USING fts4(title,category,body,tokenize=unicode61)")
        database=db
        return db
    }
    private fun rows(cursor: Cursor): List<Map<String,Any?>> = cursor.use { c ->
        val out=mutableListOf<Map<String,Any?>>()
        while(c.moveToNext()) {
            val row=mutableMapOf<String,Any?>()
            for(i in 0 until c.columnCount) row[c.getColumnName(i)]=when(c.getType(i)) {
                Cursor.FIELD_TYPE_INTEGER -> c.getLong(i)
                Cursor.FIELD_TYPE_FLOAT -> c.getDouble(i)
                Cursor.FIELD_TYPE_NULL -> null
                else -> c.getString(i)
            }
            out.add(row)
        }
        out
    }
    private fun field(o:JSONObject,key:String,max:Int,required:Boolean=true):String {
        val value=o.opt(key)
        require(value is String || (!required && value==null)) { "Invalid field: "+key }
        val text=(value as? String ?: "").trim()
        require(text.length<=max && (!required || text.isNotEmpty())) { "Missing or oversized field: "+key }
        return text
    }
    private fun importPack(db:SQLiteDatabase,file:File,expectedId:String?):Int {
        require(file.isFile && file.length() in 1..67108864L) { "Pack must be 1–64 MiB." }
        file.bufferedReader(Charsets.UTF_8).use { reader ->
            val header=JSONObject(reader.readLine() ?: error("Empty pack."))
            require(header.optString("format")=="ark-knowledge-v1") { "Unsupported pack format." }
            val packId=field(header,"id",80)
            require(packId.matches(Regex("[a-z0-9][a-z0-9._-]{0,79}"))) { "Invalid pack ID." }
            if(expectedId!=null) require(packId==expectedId) { "Unexpected pack identity." }
            else require(packId!="ark-start") { "The built-in starter pack is reserved." }
            val title=field(header,"title",180)
            val description=field(header,"description",1000)
            val packLicense=field(header,"license",250)
            db.beginTransaction()
            try {
                db.rawQuery("SELECT 1 FROM packs WHERE pack_id=?",arrayOf(packId)).use { require(!it.moveToFirst()) { "Pack already installed. Remove it before reimporting." } }
                db.insertOrThrow("packs",null,ContentValues().apply {
                    put("pack_id",packId);put("title",title);put("description",description);put("license",packLicense);put("installed",System.currentTimeMillis().toString())
                })
                var count=0
                while(true) {
                    val line=reader.readLine() ?: break
                    if(line.isBlank())continue
                    require(++count<=20000 && line.length<=1200000) { "Pack exceeds article or line limit." }
                    val article=JSONObject(line)
                    val at=field(article,"title",240)
                    val cat=field(article,"category",80)
                    val body=field(article,"body",250000)
                    val source=field(article,"source",240)
                    val url=field(article,"url",1500)
                    require(Uri.parse(url).scheme=="https" && !Uri.parse(url).host.isNullOrBlank()) { "Article source must be an HTTPS URL." }
                    val id=db.insertOrThrow("articles",null,ContentValues().apply {
                        put("pack_id",packId);put("title",at);put("category",cat);put("body",body);put("source",source);put("url",url)
                        put("license",field(article,"license",250));put("author",field(article,"author",240));put("revision",field(article,"revision",80))
                    })
                    db.execSQL("INSERT INTO article_search(docid,title,category,body) VALUES(?,?,?,?)",arrayOf(id,at,cat,body))
                }
                require(count>0) { "Pack has no articles." }
                db.setTransactionSuccessful()
                return count
            } finally { db.endTransaction() }
        }
    }
    private fun search(db:SQLiteDatabase,query:String,category:String?,pack:String?,saved:Boolean,offset:Int):List<Map<String,Any?>> {
        val terms=Regex("[\\p{L}\\p{N}]+").findAll(query.take(160)).map { it.value }.take(12).toList()
        val clauses=mutableListOf<String>()
        val args=mutableListOf<String>()
        if(terms.isNotEmpty()){clauses.add("article_search MATCH ?");args.add(terms.joinToString(" "){ it.lowercase()+"*" })}
        if(!category.isNullOrEmpty()){clauses.add("a.category=?");args.add(category)}
        if(!pack.isNullOrEmpty()){clauses.add("a.pack_id=?");args.add(pack)}
        if(saved)clauses.add("a.saved=1")
        val from=if(terms.isEmpty()) "articles a" else "article_search JOIN articles a ON a.id=article_search.docid"
        val where=if(clauses.isEmpty()) "" else "WHERE "+clauses.joinToString(" AND ")
        args.add(offset.coerceIn(0,2000000).toString())
        return rows(db.rawQuery("SELECT a.id,a.title,a.category,a.source,a.pack_id,a.saved,substr(a.body,1,160) AS preview FROM "+from+" "+where+" ORDER BY a.title COLLATE NOCASE,a.id LIMIT 50 OFFSET ?",args.toTypedArray()))
    }
    private fun retrieve(db:SQLiteDatabase,query:String):List<Map<String,Any?>> {
        val terms=Regex("[\\p{L}\\p{N}]+").findAll(query.take(180)).map { it.value.lowercase() }.filter { it.length>=3 }.distinct().take(10).toList()
        if(terms.isEmpty())return emptyList()
        val expression=terms.joinToString(" OR "){ it+"*" }
        val select="SELECT a.id,a.title,a.category,a.source,a.url,a.license,a.revision,a.pack_id,snippet(article_search,'','',' … ',2,64) AS excerpt FROM article_search JOIN articles a ON a.id=article_search.docid WHERE article_search MATCH ? LIMIT 60"
        // Prioritize records matching all keywords, then fill from partial matches.
        val exact=rows(db.rawQuery(select,arrayOf(terms.joinToString(" "){it+"*"})))
        val partial=rows(db.rawQuery(select,arrayOf(expression)))
        return (exact+partial).distinctBy{it["id"]}.take(80)
    }
    private fun remove(db:SQLiteDatabase,pack:String):Int{
        require(pack!="ark-start") { "The built-in starter pack cannot be removed." }
        db.beginTransaction()
        try {
            db.execSQL("DELETE FROM article_search WHERE docid IN (SELECT id FROM articles WHERE pack_id=?)",arrayOf(pack))
            db.delete("articles","pack_id=?",arrayOf(pack))
            val n=db.delete("packs","pack_id=?",arrayOf(pack))
            db.setTransactionSuccessful()
            return n
        } finally { db.endTransaction() }
    }
}
