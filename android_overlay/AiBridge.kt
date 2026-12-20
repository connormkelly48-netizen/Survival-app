package io.github.connormkelly48netizen.ark_survival

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build
import android.os.Debug
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.StatFs
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

class AiBridge(private val context: Context, messenger: BinaryMessenger) {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val busy = AtomicBoolean(false)
    private val cancelled = AtomicBoolean(false)
    private val loaded = try { System.loadLibrary("ark_ai"); true } catch (_: UnsatisfiedLinkError) { false }
    private external fun nativeReset()
    private external fun nativeCancel()
    private external fun nativeGenerate(path: ByteArray, prompt: ByteArray, tokens: Int, threads: Int): ByteArray
    private external fun nativeMetrics(): LongArray

    private fun snapshot(): Map<String,Any?> {
        val manager=context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val mem=ActivityManager.MemoryInfo()
        manager.getMemoryInfo(mem)
        val battery=context.registerReceiver(null,IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level=battery?.getIntExtra(BatteryManager.EXTRA_LEVEL,-1) ?: -1
        val scale=battery?.getIntExtra(BatteryManager.EXTRA_SCALE,-1) ?: -1
        val temperature=battery?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE,Int.MIN_VALUE) ?: Int.MIN_VALUE
        val power=context.getSystemService(Context.POWER_SERVICE) as PowerManager
        val bm=context.getSystemService(Context.BATTERY_SERVICE) as BatteryManager
        val charge=bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CHARGE_COUNTER)
        return mapOf(
            "available" to loaded,"busy" to busy.get(),"ramBytes" to mem.totalMem,
            "availableRamBytes" to mem.availMem,"lowMemory" to mem.lowMemory,
            "freeBytes" to StatFs(context.filesDir.path).availableBytes,
            "batteryPercent" to if(level>=0 && scale>0) level*100.0/scale else null,
            "batteryTemperatureC" to if(temperature!=Int.MIN_VALUE) temperature/10.0 else null,
            "charging" to ((battery?.getIntExtra(BatteryManager.EXTRA_PLUGGED,0) ?: 0)!=0),
            "chargeMicroAh" to if(charge>0) charge else null,
            "thermalStatus" to if(Build.VERSION.SDK_INT>=29) power.currentThermalStatus else null,
            "processPssKb" to Debug.getPss()
        )
    }

    init {
        MethodChannel(messenger,"ark/ai").setMethodCallHandler { call,result ->
            when(call.method) {
                "status" -> {
                    // Memory / battery data is read off the UI thread.
                    Thread { try {val value=snapshot();main.post { result.success(value) }}
                        catch(e:Exception){main.post {result.error("ai",e.message,null)}} }.start()
                }
                "cancel" -> {
                    cancelled.set(true)
                    if(loaded && busy.get())nativeCancel()
                    result.success(null)
                }
                "generate" -> {
                    if(!loaded){result.error("ai","Native engine is unavailable on this device.",null);return@setMethodCallHandler}
                    if(!busy.compareAndSet(false,true)){result.error("ai","Generation is already running.",null);return@setMethodCallHandler}
                    cancelled.set(false)
                    nativeReset()
                    val prompt=call.argument<String>("prompt") ?: ""
                    val limit=(call.argument<Int>("tokens") ?: 192).coerceIn(32,320)
                    val threads=(call.argument<Int>("threads") ?: 2).coerceIn(1,4)
                    val model=call.argument<String>("model") ?: "compact"
                    val benchmark=call.argument<Boolean>("benchmark") ?: false
                    worker.execute {
                        val peak=AtomicLong(0)
                        val sampler=if(benchmark) Executors.newSingleThreadScheduledExecutor() else null
                        try {
                            val before=snapshot()
                            val profile=when(model){
                                "compact" -> Triple("model.gguf",400000000L..600000000L,900L*1024*1024)
                                "balanced" -> Triple("model-1.5b.gguf",1000000000L..1350000000L,2200L*1024*1024)
                                else -> error("Unknown model profile.")
                            }
                            require(before["lowMemory"]!=true && (before["availableRamBytes"] as Long)>=profile.third) { "Insufficient available memory for selected model. Close other apps or use Compact." }
                            require((before["thermalStatus"] as? Int ?: 0)<3) { "Device reports high thermal stress. Let it cool before generating." }
                            val file=File(context.getDir("flutter",Context.MODE_PRIVATE),"ark-ai/${profile.first}").canonicalFile
                            require(file.isFile && file.length() in profile.second) { "Install the selected supported model first." }
                            require(prompt.isNotBlank() && prompt.toByteArray(Charsets.UTF_8).size<=14000) { "Prompt exceeds limit." }
                            if(cancelled.get())error("Generation cancelled.")
                            if(benchmark) {
                                peak.set((before["processPssKb"] as? Long) ?: 0L)
                                sampler?.scheduleAtFixedRate({
                                    try { val pss=Debug.getPss();peak.set(maxOf(peak.get(),pss)) }catch(_:Exception){}
                                },0,1,TimeUnit.SECONDS)
                            }
                            val start=SystemClock.elapsedRealtime()
                            val out=nativeGenerate(file.path.toByteArray(Charsets.UTF_8),prompt.toByteArray(Charsets.UTF_8),limit,threads)
                            val elapsed=SystemClock.elapsedRealtime()-start
                            sampler?.shutdownNow()
                            if(cancelled.get())error("Generation cancelled.")
                            val answer=out.toString(Charsets.UTF_8).trim()
                            val m=nativeMetrics()
                            val after=snapshot()
                            val response=mapOf("answer" to answer,"elapsedMs" to elapsed,"inputTokens" to m.getOrElse(0){0L},"outputTokens" to m.getOrElse(1){0L},"loadMs" to m.getOrElse(2){0L},"prefillMs" to m.getOrElse(3){0L},"decodeMs" to m.getOrElse(4){0L},"before" to before,"after" to after,"sampledPeakPssKb" to if(benchmark)peak.get() else null,"model" to model,"threads" to threads)
                            main.post { result.success(response) }
                        } catch(e:Exception) {
                            main.post { result.error("ai",e.message ?: "Local generation failed.",null) }
                        } finally { sampler?.shutdownNow();busy.set(false) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
    fun stop() { if (loaded && busy.get()) { cancelled.set(true);nativeCancel() } }
}
