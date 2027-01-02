// What the app asks of the code it shares with Rime's own Camera app.
#include "glass.h"
#include "match.h"
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <android/bitmap.h>
#include <cstring>
#include <jni.h>
#include <list>
#include <memory>
#include <mutex>
#include <stdexcept>

using namespace rime;

namespace {
std::string words(JNIEnv *env, jstring s)
{
    if (!s) return {};
    const char *c = env->GetStringUTFChars(s, nullptr);
    std::string o = c ? c : "";
    env->ReleaseStringUTFChars(s, c);
    return o;
}
// Nothing may leave C++ but as an exception of Java's.
template <class F> auto guarded(JNIEnv *env, F f) -> decltype(f())
{
    try { return f(); } catch (const std::exception &e) { env->ThrowNew(env->FindClass("java/io/IOException"), e.what()); }
    return decltype(f())();
}
// Of the looks used last, worked out once: one takes some milliseconds.
std::shared_ptr<const Look> lookOf(const std::string &id)
{
    static std::mutex lock;
    static std::list<std::pair<std::string, std::shared_ptr<const Look>>> kept;
    const std::lock_guard held(lock);
    for (auto i = kept.begin(); i != kept.end(); ++i) if (i->first == id) { kept.splice(kept.begin(), kept, i); return kept.front().second; }
    auto l = std::make_shared<const Look>(findLook(id));
    kept.emplace_front(id, l);
    if (kept.size() > 24) kept.pop_back();
    return l;
}
Glass *glass(jlong p) { return reinterpret_cast<Glass *>(p); }

struct Ears {
    explicit Ears(int channels) : clock(channels, 48000), channels(channels) {}
    SoundClock clock; Match match; int channels;
};
Ears *ears(jlong p) { return reinterpret_cast<Ears *>(p); }
jfloatArray floats(JNIEnv *env, const std::vector<float> &v)
{
    jfloatArray a = env->NewFloatArray(jsize(v.size()));
    if (a) env->SetFloatArrayRegion(a, 0, jsize(v.size()), v.data());
    return a;
}
}

#define NATIVE(type, name) extern "C" JNIEXPORT type JNICALL Java_org_rimeos_camera_Native_##name

// ── Photos ──────────────────────────────────────────────────────────────────
NATIVE(jstring, develop)(JNIEnv *env, jobject, jobjectArray args)
{
    std::vector<std::string> a;
    for (jsize i = 0; i < env->GetArrayLength(args); i++) { const auto s = static_cast<jstring>(env->GetObjectArrayElement(args, i)); a.push_back(words(env, s)); env->DeleteLocalRef(s); }
    return guarded(env, [&] { return env->NewStringUTF(develop(a).c_str()); });
}
// Ids and names, one after the other.
NATIVE(jobjectArray, looks)(JNIEnv *env, jobject)
{
    const auto all = builtinLooks();
    jobjectArray o = env->NewObjectArray(jsize(all.size() * 2), env->FindClass("java/lang/String"), nullptr);
    jsize i = 0;
    for (const auto &l : all) for (const std::string &s : { l.id, l.name }) { const jstring j = env->NewStringUTF(s.c_str()); env->SetObjectArrayElement(o, i++, j); env->DeleteLocalRef(j); }
    return o;
}
// A .cube file's text as the camera keeps it.
NATIVE(jbyteArray, tidy)(JNIEnv *env, jobject, jbyteArray text, jboolean log)
{
    return guarded(env, [&]() -> jbyteArray {
        std::string in(size_t(env->GetArrayLength(text)), 0);
        env->GetByteArrayRegion(text, 0, jsize(in.size()), reinterpret_cast<jbyte *>(in.data()));
        const std::string out = packed(tidy(readCube(in), log));
        jbyteArray a = env->NewByteArray(jsize(out.size()));
        if (a) env->SetByteArrayRegion(a, 0, jsize(out.size()), reinterpret_cast<const jbyte *>(out.data()));
        return a;
    });
}
NATIVE(jint, kinds)(JNIEnv *env, jobject, jstring look) { return guarded(env, [&]() -> jint { return jint(kindsOf(findLook(words(env, look)).cube)); }); }
// A look onto a picture that is finished already.
NATIVE(void, dress)(JNIEnv *env, jobject, jobject bitmap, jstring look, jfloat strength)
{
    guarded(env, [&] {
        const auto l = lookOf(words(env, look));
        AndroidBitmapInfo about{};
        if (AndroidBitmap_getInfo(env, bitmap, &about) != 0 || about.format != ANDROID_BITMAP_FORMAT_RGBA_8888) throw std::runtime_error("the picture is of a kind looks can't go on");
        void *at = nullptr;
        if (l->cube.n < 2 || strength <= 0) return 0;
        if (AndroidBitmap_lockPixels(env, bitmap, &at) != 0) throw std::runtime_error("the picture can't be changed");
        const auto rows = [&](int from, int to) {
            for (int y = from; y < to; y++) {
                uint8_t *p = static_cast<uint8_t *>(at) + size_t(y) * about.stride;
                for (uint32_t x = 0; x < about.width; x++, p += 4) {
                    float c[3] = { float(p[0]) / 255, float(p[1]) / 255, float(p[2]) / 255 }; const float was[3] = { c[0], c[1], c[2] };
                    l->cube.apply(c[0], c[1], c[2]);
                    for (int k = 0; k < 3; k++) p[k] = uint8_t(std::clamp(was[k] + strength * (c[k] - was[k]), 0.f, 1.f) * 255 + 0.5f);
                }
            }
        };
        if (about.height < 400) rows(0, int(about.height)); else parallel(int(about.height), rows);
        AndroidBitmap_unlockPixels(env, bitmap);
        return 0;
    });
}

// ── The live picture and films: all on the thread that has the GL context ───
// A context that goes with surfaces of any kind, current on `surface` if this is true. Java's own eglCreateContext throws
// when it is given no configuration, which is how one asks for that.
NATIVE(jboolean, context)(JNIEnv *, jobject, jlong display, jlong surface)
{
    const auto d = reinterpret_cast<EGLDisplay>(display); const auto s = reinterpret_cast<EGLSurface>(surface);
    const char *can = eglQueryString(d, EGL_EXTENSIONS);
    if (!can || !std::strstr(can, "EGL_KHR_no_config_context")) return JNI_FALSE;
    const EGLint want[] = { EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE };
    const EGLContext c = eglCreateContext(d, EGLConfig(nullptr), EGL_NO_CONTEXT, want);
    if (c != EGL_NO_CONTEXT && eglMakeCurrent(d, s, s, c)) return JNI_TRUE;
    if (c != EGL_NO_CONTEXT) eglDestroyContext(d, c);
    eglGetError();
    return JNI_FALSE;
}
NATIVE(jlong, glass)(JNIEnv *env, jobject)
{
    return guarded(env, [&]() -> jlong {
        auto g = std::make_unique<Glass>();
        if (const std::string wrong = g->begin(true); !wrong.empty()) throw std::runtime_error(wrong);
        return reinterpret_cast<jlong>(g.release());
    });
}
NATIVE(jstring, lacks)(JNIEnv *env, jobject, jlong p) { return env->NewStringUTF(glass(p)->lacks().c_str()); }
NATIVE(void, glassEnd)(JNIEnv *, jobject, jlong p) { delete glass(p); }
NATIVE(void, forget)(JNIEnv *, jobject, jlong p) { glass(p)->forget(); }
NATIVE(void, picture)(JNIEnv *env, jobject, jlong p, jint texture, jfloatArray place, jint w, jint h, jfloat strength)
{
    Glass::Input in;
    in.texture = GLuint(texture); in.external = true; in.w = w; in.h = h;
    std::array<float, 16> m{};
    env->GetFloatArrayRegion(place, 0, 16, m.data());
    // SurfaceTexture counts from the bottom, everything here from the top.
    for (size_t i = 0; i < 4; i++) { m[12 + i] += m[4 + i]; m[4 + i] = -m[4 + i]; }
    in.place = m;
    glass(p)->picture(in, strength);
}
NATIVE(void, look)(JNIEnv *env, jobject, jlong p, jstring id) { guarded(env, [&] { glass(p)->look(lookOf(words(env, id))->cube); return 0; }); }
NATIVE(jfloatArray, noise)(JNIEnv *env, jobject, jlong p) { const auto n = glass(p)->noise(); return floats(env, { n.begin(), n.end() }); }
// x y w h, part's four, turn, mirror, strength, corner, round's three, zebra, peaking, flip
static Glass::Show shown(JNIEnv *env, jfloatArray how)
{
    std::array<float, 18> v{};
    env->GetFloatArrayRegion(how, 0, 18, v.data());
    Glass::Show s;
    s.x = int(v[0]); s.y = int(v[1]); s.w = int(v[2]); s.h = int(v[3]); s.part = { v[4], v[5], v[6], v[7] }; s.turn = int(v[8]); s.mirror = v[9] > 0;
    s.strength = v[10]; s.corner = v[11]; s.round = { v[12], v[13], v[14] }; s.zebra = v[15] > 0; s.peaking = v[16] > 0; s.flip = v[17] > 0;
    return s;
}
NATIVE(void, show)(JNIEnv *env, jobject, jlong p, jint framebuffer, jfloatArray how)
{
    const Glass::Show s = shown(env, how);
    glBindFramebuffer(GL_FRAMEBUFFER, GLuint(framebuffer));
    glass(p)->show(s);
}
NATIVE(void, read)(JNIEnv *env, jobject, jlong p, jfloatArray how, jobject bitmap)
{
    guarded(env, [&] {
        const Glass::Show s = shown(env, how);
        AndroidBitmapInfo about{}; void *at = nullptr;
        if (AndroidBitmap_getInfo(env, bitmap, &about) != 0 || about.stride != about.width * 4 || AndroidBitmap_lockPixels(env, bitmap, &at) != 0) throw std::runtime_error("the small picture can't be written");
        glass(p)->read(s, int(about.width), int(about.height), static_cast<uint8_t *>(at));
        AndroidBitmap_unlockPixels(env, bitmap);
        return 0;
    });
}

// ── Sound ───────────────────────────────────────────────────────────────────
NATIVE(jlong, ears)(JNIEnv *, jobject, jint channels) { return reinterpret_cast<jlong>(new Ears(channels)); }
NATIVE(void, earsEnd)(JNIEnv *, jobject, jlong p) { delete ears(p); }
NATIVE(void, earsBegin)(JNIEnv *, jobject, jlong p, jlong ns) { ears(p)->clock.begin(ns); }
// What of it goes into the film, its times put right.
NATIVE(jfloatArray, heard)(JNIEnv *env, jobject, jlong p, jfloatArray samples, jint frames, jlong ns)
{
    std::vector<float> in(size_t(frames) * size_t(ears(p)->channels)), out;
    env->GetFloatArrayRegion(samples, 0, jsize(in.size()), in.data());
    ears(p)->clock.add(in.data(), size_t(frames), ns, out);
    return floats(env, out);
}
NATIVE(jfloatArray, silence)(JNIEnv *env, jobject, jlong p, jlong until) { std::vector<float> out; ears(p)->clock.fill(until, out); return floats(env, out); }
// For how late one microphone is against the phone's own. NaN: not known yet.
NATIVE(jdouble, match)(JNIEnv *env, jobject, jlong p, jint which, jfloatArray samples, jint frames, jint channels, jlong ns)
{
    std::vector<float> in(size_t(frames) * size_t(channels));
    env->GetFloatArrayRegion(samples, 0, jsize(in.size()), in.data());
    ears(p)->match.add(which, in.data(), size_t(frames), channels, ns);
    return ears(p)->match.late().value_or(NAN);
}
