#include <jni.h>
#include "llama.h"
#include <algorithm>
#include <atomic>
#include <array>
#include <chrono>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <string>
#include <vector>

namespace {
std::atomic<bool> stopped{false};
std::once_flag initialized;
std::array<jlong,5> metrics{};
using Clock=std::chrono::steady_clock;
jlong millis(Clock::time_point a,Clock::time_point b) {
    return static_cast<jlong>(std::chrono::duration_cast<std::chrono::milliseconds>(b-a).count());
}
bool should_abort(void *) { return stopped.load(); }
void quiet_log(ggml_log_level, const char *, void *) { /* Never log prompt or generated content. */ }
std::string bytes(JNIEnv *env, jbyteArray buf) {
    auto length=env->GetArrayLength(buf);
    std::string result(static_cast<size_t>(length),'\0');
    if(length) env->GetByteArrayRegion(buf,0,length,reinterpret_cast<jbyte*>(result.data()));
    return result;
}
void fail(JNIEnv *env,const char *reason) {
    jclass cls=env->FindClass("java/lang/IllegalStateException");
    if(cls)env->ThrowNew(cls,reason);
}
}
extern "C" JNIEXPORT void JNICALL
Java_io_github_connormkelly48netizen_ark_1survival_AiBridge_nativeReset(JNIEnv*,jobject) {
    stopped.store(false);
    metrics.fill(0);
}
extern "C" JNIEXPORT void JNICALL
Java_io_github_connormkelly48netizen_ark_1survival_AiBridge_nativeCancel(JNIEnv*,jobject) {
    stopped.store(true);
}
extern "C" JNIEXPORT jlongArray JNICALL
Java_io_github_connormkelly48netizen_ark_1survival_AiBridge_nativeMetrics(JNIEnv *env,jobject) {
    auto result=env->NewLongArray(static_cast<jsize>(metrics.size()));
    if(result)env->SetLongArrayRegion(result,0,static_cast<jsize>(metrics.size()),metrics.data());
    return result;
}
extern "C" JNIEXPORT jbyteArray JNICALL
Java_io_github_connormkelly48netizen_ark_1survival_AiBridge_nativeGenerate(JNIEnv *env,jobject,jbyteArray path,jbyteArray input,jint token_limit,jint threads) {
    try {
        std::call_once(initialized,[]{llama_log_set(quiet_log,nullptr);llama_backend_init();});
        if(stopped.load())throw std::runtime_error("Generation cancelled.");
        const std::string file=bytes(env,path), prompt=bytes(env,input);
        if(prompt.empty()||prompt.size()>14000)throw std::runtime_error("Prompt too long.");
        const auto started=Clock::now();
        auto mp=llama_model_default_params();
        mp.n_gpu_layers=0;
        mp.use_mmap=true;
        std::unique_ptr<llama_model,decltype(&llama_model_free)> model(llama_model_load_from_file(file.c_str(),mp),llama_model_free);
        if(!model)throw std::runtime_error("Cannot load the installed model.");
        if(stopped.load())throw std::runtime_error("Generation cancelled.");
        const auto *vocab=llama_model_get_vocab(model.get());
        int n=llama_tokenize(vocab,prompt.data(),static_cast<int>(prompt.size()),nullptr,0,true,true);
        if(n>=0||n < -3600)throw std::runtime_error("Question and references exceed the context budget.");
        std::vector<llama_token> tokens(static_cast<size_t>(-n));
        n=llama_tokenize(vocab,prompt.data(),static_cast<int>(prompt.size()),tokens.data(),static_cast<int>(tokens.size()),true,true);
        if(n<=0)throw std::runtime_error("Prompt tokenization failed.");
        tokens.resize(static_cast<size_t>(n));
        const int limit=std::clamp(static_cast<int>(token_limit),32,320);
        auto cp=llama_context_default_params();
        cp.n_ctx=4096;
        cp.n_batch=512;
        cp.n_ubatch=256;
        cp.n_threads=std::clamp(static_cast<int>(threads),1,4);
        cp.n_threads_batch=cp.n_threads;
        cp.abort_callback=should_abort;
        cp.abort_callback_data=nullptr;
        std::unique_ptr<llama_context,decltype(&llama_free)> ctx(llama_init_from_model(model.get(),cp),llama_free);
        if(!ctx)throw std::runtime_error("Not enough memory to initialize the model.");
        auto sp=llama_sampler_chain_default_params();
        std::unique_ptr<llama_sampler,decltype(&llama_sampler_free)> sampler(llama_sampler_chain_init(sp),llama_sampler_free);
        if(!sampler)throw std::runtime_error("Cannot initialize sampler.");
        llama_sampler_chain_add(sampler.get(),llama_sampler_init_greedy());
        metrics[0]=static_cast<jlong>(tokens.size());
        const auto loaded=Clock::now();
        metrics[2]=millis(started,loaded);
        for(size_t offset=0;offset<tokens.size();offset+=512) {
            if(stopped.load())throw std::runtime_error("Generation cancelled.");
            int count=static_cast<int>(std::min<size_t>(512,tokens.size()-offset));
            if(llama_decode(ctx.get(),llama_batch_get_one(tokens.data()+offset,count))!=0)
                throw std::runtime_error(stopped.load()?"Generation cancelled.":"Failed to evaluate reference context.");
        }
        const auto prefilled=Clock::now();
        metrics[3]=millis(loaded,prefilled);
        std::string output;
        for(int i=0;i<limit&&!stopped.load();++i) {
            llama_token next=llama_sampler_sample(sampler.get(),ctx.get(),-1);
            if(llama_vocab_is_eog(vocab,next))break;
            ++metrics[1];
            char piece[256];
            int len=llama_token_to_piece(vocab,next,piece,sizeof(piece),0,false);
            if(len<0) {
                if(len < -8192)throw std::runtime_error("Invalid model token.");
                std::vector<char> larger(static_cast<size_t>(-len));
                len=llama_token_to_piece(vocab,next,larger.data(),static_cast<int>(larger.size()),0,false);
                if(len<0)throw std::runtime_error("Cannot decode model token.");
                output.append(larger.data(),static_cast<size_t>(len));
            } else output.append(piece,static_cast<size_t>(len));
            if(output.size()>20000)break;
            if(i+1<limit&&llama_decode(ctx.get(),llama_batch_get_one(&next,1))!=0)
                throw std::runtime_error(stopped.load()?"Generation cancelled.":"Generation failed.");
        }
        metrics[4]=millis(prefilled,Clock::now());
        if(stopped.load())throw std::runtime_error("Generation cancelled.");
        jbyteArray result=env->NewByteArray(static_cast<jsize>(output.size()));
        if(result&&!output.empty())env->SetByteArrayRegion(result,0,static_cast<jsize>(output.size()),reinterpret_cast<const jbyte*>(output.data()));
        return result;
    } catch(const std::exception &e) {
        fail(env,e.what());return nullptr;
    } catch(...) {
        fail(env,"Unknown native inference error.");return nullptr;
    }
}
