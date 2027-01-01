#include "view.h"
#include <chrono>
#include <deque>
#include "film.h"
#include <QFile>
#include <QFloat16>
#include <QOpenGLContext>
#include <QOpenGLFunctions>
#include <rhi/qrhi.h>
#define EGL_NO_X11
#include <EGL/egl.h>
#include <EGL/eglext.h>

using namespace rime;

namespace {
int64_t clockNow() { return std::chrono::steady_clock::now().time_since_epoch().count(); }      // CLOCK_MONOTONIC, as a frame's own time

QShader shader(const char *name)
{
    QFile f(QLatin1String(":/rime/camera/") + QLatin1String(name) + QLatin1String(".qsb"));
    return f.open(QIODevice::ReadOnly) ? QShader::fromSerialized(f.readAll()) : QShader();
}

struct Block { float v[44]; };

class Renderer final : public QQuickRhiItemRenderer
{
    struct Target {
        std::unique_ptr<QRhiTexture> texture;
        std::unique_ptr<QRhiRenderPassDescriptor> pass;
        std::unique_ptr<QRhiTextureRenderTarget> to;
        void make(QRhi *r, QRhiTexture::Format f, QSize size, QRhiTexture::Flags more = {})
        {
            if (texture && texture->pixelSize() == size) return;
            to.reset(); pass.reset();
            texture.reset(r->newTexture(f, size, 1, QRhiTexture::RenderTarget | more));
            texture->create();
            to.reset(r->newTextureRenderTarget({ QRhiColorAttachment(texture.get()) }));
            pass.reset(to->newCompatibleRenderPassDescriptor());
            to->setRenderPassDescriptor(pass.get());
            to->create();
        }
        // Around a texture that is there already, which stays its maker's.
        bool wrap(QRhi *r, QRhiTexture::Format f, QSize size, GLuint name)
        {
            texture.reset(r->newTexture(f, size, 1, QRhiTexture::RenderTarget));
            if (!texture->createFrom({ quint64(name), 0 })) return false;
            to.reset(r->newTextureRenderTarget({ QRhiColorAttachment(texture.get()) }));
            pass.reset(to->newCompatibleRenderPassDescriptor());
            to->setRenderPassDescriptor(pass.get());
            return to->create();
        }
    };
    // A step may be drawn for several frames at once, and each needs numbers of its own: the GPU reads them only afterwards.
    static constexpr int kMost = 7;
    struct Pass {
        struct One { std::unique_ptr<QRhiBuffer> block; std::unique_ptr<QRhiShaderResourceBindings> binds; QList<QRhiTexture *> bound; };
        std::array<One, kMost> each;
        std::unique_ptr<QRhiGraphicsPipeline> pipe;
        QList<quint32> made;      // the kind of target its pipeline is for
    };
    int slot = 0;                     // which of the frames being drawn this is

    QRhi *rhi_ = nullptr; bool thorough = true;
    std::unique_ptr<QRhiSampler> linear, nearest;
    std::unique_ptr<QRhiTexture> raw, around, look;
    Target light, luma, chroma;
    // A film's frame, as an encoder takes it, and the tables that make it (shaders/film.glsl).
    Target bright, differences, tones, colours; Pass toning, colouring, y, straight, uv, shown;
    std::shared_ptr<const Look> tabled; float strength = -1;
    const Film *framed = nullptr;     // whose frame is the newest
    Target *newY = nullptr, *newUv = nullptr;      // and where it is
    // The encoder's own pictures, for a GPU that can draw where the encoder reads.
    struct Shared { Target y, uv; GLuint names[2] = {}; EGLImageKHR images[2] = {}; };
    std::vector<Shared> shared; std::weak_ptr<Film> sharedWith; bool sharing = false;
    // The picture without its noise: one is made from the other, by turns.
    Target calm[2]; Pass calming[2]; int latest = -1;
    // For films also where things move (as glass.cpp does): where each part was, looked for in small pictures of it.
    Target quarter[2], tiny[2], coarse, fine, exact[2], clean; Pass resting, shrink[2], shrink2[2], seek[2], follow[2], polish[2], quiet[2];
    int followed = 0;                 // pictures in a row that were
    Steady::Shift place; double brightness = 0;
    Pass unpack, whole, screen, packY, packUv;
    bool wasWhole = false;
    std::shared_ptr<const Shown> now;
    std::shared_ptr<const Look> lookIn;
    uint32_t drawn = 0;
    bool zebra = false, peaking = false;
    std::shared_ptr<Film> recorder;
    std::shared_ptr<CameraView::Times> counter;
    int64_t drawnAt = 0;
    // An upload may read a frame's memory until the GPU has it, and no longer: the camera has room for twelve.
    std::array<std::vector<std::shared_ptr<const Shown>>, 4> keep;
    std::deque<std::shared_ptr<const Shown>> undrawn;

    void prepare(Pass &p, const char *frag, QRhiRenderTarget *to, const QList<QRhiTexture *> &textures, bool exact, bool numbers = true, unsigned alsoExact = 0)
    {
        Pass::One &o = p.each[size_t(slot)];
        if (!o.block) { o.block.reset(rhi_->newBuffer(QRhiBuffer::Dynamic, QRhiBuffer::UniformBuffer, sizeof(Block))); o.block->create(); }
        if (!o.binds || o.bound != textures) {
            // Other pictures of the same kind need no new pipeline: film and noise take turns between several.
            const bool same = o.binds && o.bound.size() == textures.size();
            if (!same) o.binds.reset(rhi_->newShaderResourceBindings());
            QList<QRhiShaderResourceBinding> b;
            if (numbers) b << QRhiShaderResourceBinding::uniformBuffer(0, QRhiShaderResourceBinding::FragmentStage, o.block.get());
            for (int i = 0; i < textures.size(); i++) b << QRhiShaderResourceBinding::sampledTexture(i + 1, QRhiShaderResourceBinding::FragmentStage, textures[i], exact || (alsoExact >> i & 1) ? nearest.get() : linear.get());
            o.binds->setBindings(b.cbegin(), b.cend());
            if (same) o.binds->updateResources(); else o.binds->create();
            o.bound = textures;
        }
        if (const QList<quint32> kind = to->renderPassDescriptor()->serializedFormat(); !p.pipe || p.made != kind) {
            p.pipe.reset(rhi_->newGraphicsPipeline());
            p.pipe->setShaderStages({ { QRhiShaderStage::Vertex, shader("fill.vert") }, { QRhiShaderStage::Fragment, shader(frag) } });
            p.pipe->setVertexInputLayout({});
            p.pipe->setShaderResourceBindings(o.binds.get());
            p.pipe->setRenderPassDescriptor(to->renderPassDescriptor());
            p.pipe->setSampleCount(to->sampleCount());
            if (!p.pipe->create() && counter && !counter->broken.exchange(true)) qWarning("camera: this graphics driver can't draw the live picture (%s)", frag);
            p.made = kind;
        }
    }
    void run(QRhiCommandBuffer *cb, Pass &p, QRhiRenderTarget *to, QRhiResourceUpdateBatch *before = nullptr, QRhiResourceUpdateBatch *after = nullptr)
    {
        cb->beginPass(to, Qt::black, { 1.0f, 0 }, before);
        cb->setGraphicsPipeline(p.pipe.get());
        cb->setViewport({ 0, 0, float(to->pixelSize().width()), float(to->pixelSize().height()) });
        cb->setShaderResources(p.each[size_t(slot)].binds.get());
        cb->draw(3);
        cb->endPass(after);
    }
    // Little noise needs no cure, and costs no battery then.
    void soothe(QRhiCommandBuffer *cb, QRhiResourceUpdateBatch *&up, bool noisy)
    {
        const QSize size = light.texture->pixelSize();
        if (!noisy || !rhi_->isTextureFormatSupported(QRhiTexture::RGBA16F, QRhiTexture::RenderTarget)) { latest = -1; followed = 0; return; }
        const bool known = latest >= 0 && calm[latest].texture->pixelSize() == size;
        const int to = known ? 1 - latest : 0;
        for (Target &t : calm) t.make(rhi_, QRhiTexture::RGBA16F, size);
        const double bright = now->raw.taken.light();
        const float gain = known ? float(std::sqrt(bright / brightness)) : 1;
        // What follows movement too. Up to 1440p at 30, and not on a phone's graphics (see initialize()).
        if (thorough && recorder && double(size.width()) * size.height() * recorder->settings().fps < 1e8) {
            track(cb, up, size, to, known, gain);
            latest = to; place = now->place; brightness = bright;
            return;
        }
        followed = 0;
        prepare(calming[to], "calm.frag", calm[to].to.get(), { light.texture.get(), calm[1 - to].texture.get() }, false);
        Block b{};
        // More than was measured, which is the quietest quarter's; the dark and the corners have more.
        const float variance = 2.2f * now->noise * now->noise;
        const float v[] = { 1, 0, 0, 0, float(size.width()), float(size.height()), 1.f / float(size.width()), 1.f / float(size.height()),
                            variance, gain, known ? 1.f : 0.f, 0, now->place.x - place.x, now->place.y - place.y, 0, 0 };
        std::memcpy(b.v, v, sizeof v);
        up->updateDynamicBuffer(calming[to].each[size_t(slot)].block.get(), 0, sizeof b, &b);
        run(cb, calming[to], calm[to].to.get(), up);
        up = rhi_->nextResourceUpdateBatch();
        latest = to; place = now->place; brightness = bright;
    }
    void track(QRhiCommandBuffer *cb, QRhiResourceUpdateBatch *&up, QSize size, int to, bool known, float gain)
    {
        const int from = 1 - to;
        const auto part = [](QSize s) { return QSize((s.width() + 3) / 4, (s.height() + 3) / 4); };
        const QSize q = part(size), t = part(q);
        if (!quarter[0].texture || quarter[0].texture->pixelSize() != q) followed = 0;
        for (Target &i : quarter) i.make(rhi_, QRhiTexture::RGBA16F, q);
        for (Target *i : { &tiny[0], &tiny[1], &coarse, &fine, &exact[0], &exact[1] }) i->make(rhi_, QRhiTexture::RGBA16F, t);
        const auto of = [](const Target &i) { return i.texture.get(); };
        const auto plain = [&](Pass &p, const char *frag, Target &into, const QList<QRhiTexture *> &in) {
            prepare(p, frag, into.to.get(), in, false, false);
            run(cb, p, into.to.get(), up); up = rhi_->nextResourceUpdateBatch();
        };
        plain(shrink[to], "small.frag", quarter[to], { of(light) });
        plain(shrink2[to], "small.frag", tiny[to], { of(quarter[to]) });
        // The camera says how the hand moved. Noise is even in square roots but for the sensor's own, which shows in the dark
        // and grows with its gain; and the filling in of colours spreads it over neighbours, so more is allowed for it.
        const float x = place.x - now->place.x, y = place.y - now->place.y, hiss = now->noise * now->noise;
        const float own = 0.0014f * float(now->raw.taken.gain);
        const auto dark = [&](int i) { const float v = float(i) / 7; return hiss * (1 + own / (v * v + 0.004f)) / (1 + own / 0.1f); };
        known = known && followed > 0;
        if (known) {
            step(cb, up, seek[to], "motion.frag", coarse, { of(tiny[to]), of(tiny[from]), of(tiny[from]), of(tiny[from]) }, { 1, 0, 0, 0, 4, 0, gain, 0, x, y, 0, 0 });
            step(cb, up, follow[to], "motion.frag", fine, { of(quarter[to]), of(quarter[from]), of(coarse), followed > 1 ? of(exact[from]) : of(coarse) },
                { 1, 0, 0, 0, 2, 1, gain, 0, x, y, 0.15f * now->noise, 0 }, 0b1100);
            step(cb, up, polish[to], "polish.frag", exact[to], { of(light), of(calm[from]), of(fine) }, { 1, 0, 0, 0, gain, 0, 0, 0 }, 0b100);
        }
        step(cb, up, quiet[to], "quiet.frag", calm[to], { of(light), of(calm[from]), of(exact[to]) },
            { 1, 0, 0, 0, 24, 2.5f, known ? 1.f : 0.f, gain, dark(0), dark(1), dark(2), dark(3), dark(4), dark(5), dark(6), dark(7), 2, 1, 0, 0 }, 0b100);
        clean.make(rhi_, light.texture->format(), size);
        step(cb, up, resting, "rest.frag", clean, { of(calm[to]) }, { 1, 0, 0, 0, 2.5f, 1, 1, 0, dark(0), dark(1), dark(2), dark(3), dark(4), dark(5), dark(6), dark(7) });
        followed++;
    }
    static void fill(Block &b, const Live &l, float flip, int marks, QSize size)
    {
        const auto p = placing(l);
        const Cube *c = l.look && l.look->cube.n ? &l.look->cube : nullptr;
        const float v[] = {
            flip, 0, 0, 0,
            p[0], p[1], p[2], 0, p[3], p[4], p[5], 0,
            l.wb[0], l.wb[1], l.wb[2], 0,
            l.ccm[0], l.ccm[1], l.ccm[2], 0, l.ccm[3], l.ccm[4], l.ccm[5], 0, l.ccm[6], l.ccm[7], l.ccm[8], 0,
            l.tone.gain, l.tone.lift, l.tone.black, l.strength,
            c ? float(c->n) : 0, c ? c->low[0] : 0, c ? c->low[1] : 0, c ? c->low[2] : 0,
            c ? 1 / (c->high[0] - c->low[0]) : 1, c ? 1 / (c->high[1] - c->low[1]) : 1, c ? 1 / (c->high[2] - c->low[2]) : 1, float(marks),
            1.f / float(size.width()), 1.f / float(size.height()), 0, 0 };
        static_assert(sizeof v == sizeof b.v);
        std::memcpy(b.v, v, sizeof v);
    }

    static int red(const RawView &v) { for (int i = 0; i < 4; i++) if (v.cfa[size_t(i)] == 0) return i; return 0; }
    // One step of a film's: its numbers, then the drawing.
    void step(QRhiCommandBuffer *cb, QRhiResourceUpdateBatch *&up, Pass &p, const char *frag, Target &to, const QList<QRhiTexture *> &textures, std::initializer_list<float> numbers, unsigned exact = 0)
    {
        prepare(p, frag, to.to.get(), textures, false, true, exact);
        Block b{}; std::copy(numbers.begin(), numbers.end(), b.v);
        up->updateDynamicBuffer(p.each[size_t(slot)].block.get(), 0, sizeof b, &b);
        run(cb, p, to.to.get(), up);
        up = rhi_->nextResourceUpdateBatch();
    }
    template <typename F> static F egl(const char *name) { return reinterpret_cast<F>(QOpenGLContext::currentContext()->getProcAddress(name)); }
    static EGLDisplay display() { const auto f = egl<EGLDisplay (*)()>("eglGetCurrentDisplay"); return f ? f() : EGL_NO_DISPLAY; }
    void unshare()
    {
        QOpenGLContext *gl = QOpenGLContext::currentContext();
        const auto destroy = gl && !shared.empty() ? egl<PFNEGLDESTROYIMAGEKHRPROC>("eglDestroyImageKHR") : nullptr;
        newY = newUv = nullptr; framed = nullptr;
        for (Shared &p : shared) {
            const std::array<GLuint, 2> names{ p.names[0], p.names[1] }; const std::array<EGLImageKHR, 2> images{ p.images[0], p.images[1] };
            p.y = {}; p.uv = {};
            if (gl) gl->functions()->glDeleteTextures(2, names.data());
            for (EGLImageKHR i : images) if (i && destroy) destroy(display(), i);
        }
        shared.clear(); sharing = false;
    }
    // Once for each film. Where the GPU can't, the film's pictures are read back and copied.
    void share(QRhiCommandBuffer *cb)
    {
        if (sharedWith.lock() == recorder) return;
        cb->beginExternal();
        unshare(); sharedWith = recorder;
        QOpenGLContext *gl = rhi_->backend() == QRhi::OpenGLES2 && recorder->phone() ? QOpenGLContext::currentContext() : nullptr;
        const auto make = gl ? egl<PFNEGLCREATEIMAGEKHRPROC>("eglCreateImageKHR") : nullptr;
        const auto use = gl ? egl<PFNGLEGLIMAGETARGETTEXTURE2DOESPROC>("glEGLImageTargetTexture2DOES") : nullptr;
        const EGLDisplay d = gl ? display() : EGL_NO_DISPLAY;
        if (make && use && d != EGL_NO_DISPLAY) {
            QOpenGLFunctions *f = gl->functions();
            while (f->glGetError() != GL_NO_ERROR) { }
            sharing = true; shared.resize(size_t(recorder->phone()->count()));
            for (int i = 0; i < recorder->phone()->count() && sharing; i++) {
                const Encoder::Picture &p = recorder->phone()->picture(i); Shared &to = shared[size_t(i)];
                f->glGenTextures(2, to.names);
                for (int k = 0; k < 2 && sharing; k++) {
                    const QSize size(recorder->width() >> k, recorder->height() >> k);
                    const EGLint how[] = { EGL_WIDTH, size.width(), EGL_HEIGHT, size.height(), EGL_LINUX_DRM_FOURCC_EXT, k ? 0x38385247 : 0x20203852,      // GR88, R8
                        EGL_DMA_BUF_PLANE0_FD_EXT, p.fd, EGL_DMA_BUF_PLANE0_OFFSET_EXT, k ? EGLint(p.chroma) : 0, EGL_DMA_BUF_PLANE0_PITCH_EXT, p.stride,
                        EGL_DMA_BUF_PLANE0_MODIFIER_LO_EXT, 0, EGL_DMA_BUF_PLANE0_MODIFIER_HI_EXT, 0, EGL_NONE };
                    to.images[k] = make(d, EGL_NO_CONTEXT, EGL_LINUX_DMA_BUF_EXT, nullptr, how);
                    if (!to.images[k]) { sharing = false; break; }
                    f->glBindTexture(GL_TEXTURE_2D, to.names[k]);
                    use(GL_TEXTURE_2D, to.images[k]);
                    sharing = f->glGetError() == GL_NO_ERROR && (k ? to.uv : to.y).wrap(rhi_, k ? QRhiTexture::RG8 : QRhiTexture::R8, size, to.names[k]);
                }
            }
            f->glBindTexture(GL_TEXTURE_2D, 0);
        }
        if (!sharing && recorder->phone()) { const std::weak_ptr<Film> with = sharedWith; unshare(); sharedWith = with; qWarning("camera: the encoder's memory can't be drawn in; its pictures are copied"); }
        cb->endExternal();
    }
    // A file that can be read once the GPU has drawn everything up to here; -1 when it has already.
    int fence(QRhiCommandBuffer *cb)
    {
        cb->beginExternal();
        const auto create = egl<PFNEGLCREATESYNCKHRPROC>("eglCreateSyncKHR"); const auto destroy = egl<PFNEGLDESTROYSYNCKHRPROC>("eglDestroySyncKHR");
        const auto file = egl<PFNEGLDUPNATIVEFENCEFDANDROIDPROC>("eglDupNativeFenceFDANDROID");
        QOpenGLFunctions *f = QOpenGLContext::currentContext()->functions();
        const EGLDisplay d = display();
        const EGLSyncKHR s = create && destroy && file ? create(d, EGL_SYNC_NATIVE_FENCE_ANDROID, nullptr) : EGL_NO_SYNC_KHR;
        int fd = -1;
        if (s != EGL_NO_SYNC_KHR) { f->glFlush(); fd = file(d, s); destroy(d, s); }
        if (fd < 0) f->glFinish();
        cb->endExternal();
        return fd;
    }
    void frame(QRhiCommandBuffer *cb, QRhiResourceUpdateBatch *&up, const Live &l, QSize size, QRhiTexture *from, Shared *into, bool direct)
    {
        if (!into) { bright.make(rhi_, QRhiTexture::R8, size); differences.make(rhi_, QRhiTexture::RG8, size / 2); }
        newY = into ? &into->y : &bright; newUv = into ? &into->uv : &differences;
        constexpr int kTile = 48; constexpr float kAcross = 128, kDown = 32;
        tones.make(rhi_, rhi_->isTextureFormatSupported(QRhiTexture::R16F, QRhiTexture::RenderTarget) ? QRhiTexture::R16F : QRhiTexture::RGBA16F, QSize(int(kAcross), int(kDown)));
        const Cube *c = l.look && l.look->cube.n ? &l.look->cube : nullptr;
        if (!colours.texture || tabled != l.look || strength != l.strength) {
            colours.make(rhi_, QRhiTexture::RGBA8, QSize(kTile * kTile, kTile));
            step(cb, up, colouring, "film-colour.frag", colours, { look.get() }, { 1, 0, 0, 0, 0, 0, 0, l.strength, float(kTile), 0, 0, 0,
                c ? float(c->n) : 0, c ? c->low[0] : 0, c ? c->low[1] : 0, c ? c->low[2] : 0,
                c ? 1 / (c->high[0] - c->low[0]) : 1, c ? 1 / (c->high[1] - c->low[1]) : 1, c ? 1 / (c->high[2] - c->low[2]) : 1, 0 });
            tabled = l.look; strength = l.strength;
        }
        step(cb, up, toning, "film-tone.frag", tones, {}, { 1, 0, 0, 0, l.tone.gain, l.tone.lift, l.tone.black, 0, kAcross, kDown, 0, 0 });
        if (direct) {
            const RawView &v = now->raw.view;
            step(cb, up, straight, "film-y.frag", *newY, { raw.get(), around.get(), tones.texture.get(), colours.texture.get() }, { 1, 0, 0, 0,
                float(v.width), float(v.height), 0, 0, v.black, 1 / (v.white - v.black), 0, 0, float(red(v) % 2), float(red(v) / 2), 0, 0, l.wb[0], l.wb[1], l.wb[2], 0,
                l.ccm[0], l.ccm[1], l.ccm[2], 0, l.ccm[3], l.ccm[4], l.ccm[5], 0, l.ccm[6], l.ccm[7], l.ccm[8], 0, kAcross, kDown, float(kTile), 0 });
        }
        const auto p = placing(l);
        for (const bool colour : { false, true })
            if (colour || !direct) step(cb, up, colour ? uv : y, "film-light.frag", colour ? *newUv : *newY, { from, around.get(), tones.texture.get(), colours.texture.get() }, { 1, 0, 0, 0,
                p[0], p[1], p[2], 0, p[3], p[4], p[5], 0, l.wb[0], l.wb[1], l.wb[2], 0,
                l.ccm[0], l.ccm[1], l.ccm[2], 0, l.ccm[3], l.ccm[4], l.ccm[5], 0, l.ccm[6], l.ccm[7], l.ccm[8], 0, kAcross, kDown, float(kTile), 0, colour ? 1.f : 0.f, 0, 0, 0 });
    }

    ~Renderer() override { unshare(); }
    void initialize(QRhiCommandBuffer *) override
    {
        if (rhi_ == rhi()) return;
        rhi_ = rhi();
        // Films' thorough denoising, measured on the Pixel 7a's Mali at 572 MHz: 75 ms a picture in 1080p and 103 in 1440p, where
        // 33 are to be had. The quick one takes 8 and 11.
        const QByteArray wish = qgetenv("RIME_CAMERA_DENOISE");
        thorough = wish == "thorough" || (wish != "quick" && !rhi_->driverInfo().deviceName.contains("Mali"));
        unshare(); sharedWith.reset();
        linear.reset(rhi_->newSampler(QRhiSampler::Linear, QRhiSampler::Linear, QRhiSampler::None, QRhiSampler::ClampToEdge, QRhiSampler::ClampToEdge));
        nearest.reset(rhi_->newSampler(QRhiSampler::Nearest, QRhiSampler::Nearest, QRhiSampler::None, QRhiSampler::ClampToEdge, QRhiSampler::ClampToEdge));
        linear->create(); nearest->create();
        around.reset(rhi_->newTexture(QRhiTexture::R16F, QSize(Measured::kW, Measured::kH)));
        around->create();
    }
    void synchronize(QQuickRhiItem *i) override
    {
        auto *item = static_cast<CameraView *>(i);
        const QPointer<RimeCamera> camera = item->camera();
        counter = item->counter();
        counter->thorough = thorough;
        zebra = item->zebra(); peaking = item->peaking();
        now = camera ? camera->shown() : nullptr;
        recorder = camera ? camera->film() : nullptr;
        undrawn = camera ? camera->undrawn() : decltype(undrawn)();
        if (!recorder || recorder->settings().slow <= 1) undrawn.clear();
    }
    void render(QRhiCommandBuffer *cb) override
    {
        // A slow film has more frames than the screen: those in between are only filmed.
        slot = 0;
        keep[size_t(rhi_->currentFrameSlot()) % keep.size()].clear();      // what was drawn with these is done
        if (const std::shared_ptr<const Shown> newest = now; newest) {
            for (const auto &s : undrawn) if (s != newest && slot < kMost - 1) { now = s; draw(cb, false); slot++; }
            now = newest;
        }
        undrawn.clear();
        draw(cb, true);
        slot = 0;
    }
    void draw(QRhiCommandBuffer *cb, bool show)
    {
        if (!now || !now->raw) { cb->beginPass(renderTarget(), Qt::black, { 1.0f, 0 }); cb->endPass(); return; }
        const RawView &v = now->raw.view;
        const Live &l = now->live;
        const QSize sensor(v.width, v.height);
        QRhiResourceUpdateBatch *up = rhi_->nextResourceUpdateBatch();
        const bool fresh = drawn != now->serial;
        // Film and zoom want every pixel; otherwise a quarter of them is already more than the screen has.
        const QSize screenSize = renderTarget()->pixelSize();
        const bool lying = l.rotate == 90 || l.rotate == 270;
        const float have = l.crop.w * float(v.width) / 2, want = float(lying ? screenSize.height() : screenSize.width());
        // A film with the sensor's own pixels, as they lie, is made of raw in one step.
        const bool noisy = !(recorder && recorder->settings().slow > 1) && now->noise >= (latest >= 0 ? 0.008f : 0.010f);
        const bool direct = recorder && !noisy && QSize(recorder->width(), recorder->height()) == sensor && !((l.rotate + recorder->turn()) % 360) && l.crop.w > 0.9999f && l.crop.h > 0.9999f;
        const bool all = (recorder && !direct) || have < want * 0.7f;
        if (fresh || wasWhole != all) {
            const QSize packed(v.stride, v.height);
            if (!raw || raw->pixelSize() != packed) { raw.reset(rhi_->newTexture(QRhiTexture::R8, packed)); raw->create(); }
            keep[size_t(rhi_->currentFrameSlot()) % keep.size()].push_back(now);
            QRhiTextureSubresourceUploadDescription d(QByteArray::fromRawData(reinterpret_cast<const char *>(v.data), qsizetype(v.stride) * v.height));
            d.setDataStride(quint32(v.stride));
            up->uploadTexture(raw.get(), QRhiTextureUploadEntry(0, 0, d));
            std::array<qfloat16, size_t(Measured::kW) * Measured::kH> a;
            for (size_t i = 0; i < a.size(); i++) a[i] = qfloat16(l.around[i]);
            up->uploadTexture(around.get(), QRhiTextureUploadEntry(0, 0, QRhiTextureSubresourceUploadDescription(a.data(), quint32(sizeof a))));
            light.make(rhi_, rhi_->isTextureFormatSupported(QRhiTexture::RGB10A2, QRhiTexture::RenderTarget) ? QRhiTexture::RGB10A2 : QRhiTexture::RGBA8, all ? sensor : sensor / 2);
            Pass &p = all ? whole : unpack;
            prepare(p, all ? "full.frag" : "quad.frag", light.to.get(), { raw.get() }, true);
            Block b{}; const float s[] = { 1, 0, 0, 0, float(v.width), float(v.height), 0, 0, v.black, 1 / (v.white - v.black), 0, 0, float(red(v) % 2), float(red(v) / 2), 0, 0 };
            std::memcpy(b.v, s, sizeof s);
            up->updateDynamicBuffer(p.each[size_t(slot)].block.get(), 0, sizeof b, &b);
            run(cb, p, light.to.get(), up);
            up = rhi_->nextResourceUpdateBatch();
            wasWhole = all;
            soothe(cb, up, noisy);
        }
        if (!look || lookIn != l.look) {
            lookIn = l.look;
            const bool any = lookIn && lookIn->cube.n;
            const int n = any ? lookIn->cube.n : 1;
            if (!look || look->pixelSize() != QSize(n * n, n)) { look.reset(rhi_->newTexture(QRhiTexture::RGBA8, QSize(n * n, n))); look->create(); }
            const std::vector<uint32_t> made = !any ? std::vector<uint32_t>{ 0xff000000u } : lookIn->packed.empty() ? atlas(lookIn->cube) : std::vector<uint32_t>();
            const std::vector<uint32_t> &a = made.empty() ? lookIn->packed : made;
            counter->look = float(clockNow() - now->lookAsked) / 1e6f;
            up->uploadTexture(look.get(), QRhiTextureUploadEntry(0, 0, QRhiTextureSubresourceUploadDescription(a.data(), quint32(a.size() * 4))));
        }
        const QList<QRhiTexture *> in{ latest >= 0 ? (followed ? clean : calm[latest]).texture.get() : light.texture.get(), around.get(), look.get() };

        if (recorder && fresh) {
            Live f = l;
            f.mirror = false; f.rotate = (l.rotate + recorder->turn()) % 360;
            const QSize size(recorder->width(), recorder->height());
            share(cb);
            const int place = sharing ? recorder->take(now->raw.ns) : -1;
            frame(cb, up, f, size, in[0], place >= 0 ? &shared[size_t(place)] : nullptr, direct); framed = recorder.get();
            if (place >= 0) recorder->give(place, now->raw.ns, fence(cb));
            else if (!sharing) {
                luma.make(rhi_, QRhiTexture::RGBA8, QSize(size.width() / 4, size.height()), QRhiTexture::UsedAsTransferSource);
                chroma.make(rhi_, QRhiTexture::RGBA8, QSize(size.width() / 4, size.height() / 2), QRhiTexture::UsedAsTransferSource);
                prepare(packY, "luma.frag", luma.to.get(), { bright.texture.get() }, true, false);
                prepare(packUv, "chroma.frag", chroma.to.get(), { differences.texture.get() }, true, false);
                // Both come back when the GPU is done with them, in order.
                struct Back { QRhiReadbackResult y, uv; };
                auto *back = new Back;
                const std::shared_ptr<Film> to = recorder; const int64_t ns = now->raw.ns;
                back->uv.completed = [back, to, ns] { to->picture(ns, back->y.data, back->uv.data); delete back; };
                QRhiResourceUpdateBatch *a = rhi_->nextResourceUpdateBatch(), *c = rhi_->nextResourceUpdateBatch();
                a->readBackTexture(QRhiReadbackDescription(luma.texture.get()), &back->y);
                c->readBackTexture(QRhiReadbackDescription(chroma.texture.get()), &back->uv);
                run(cb, packY, luma.to.get(), nullptr, a);
                run(cb, packUv, chroma.to.get(), nullptr, c);
            }
        }

        if (fresh) {
            const int64_t at = clockNow();
            const float late = float(at - now->raw.ns) / 1e6f, gap = drawnAt ? float(at - drawnAt) / 1e6f : 0;
            ++counter->frames; const int n = ++counter->counted;
            counter->late = counter->late + (late - counter->late) / float(n);
            counter->gap = std::max(counter->gap.load(), gap);
            drawnAt = at;
        }
        drawn = now->serial;
        if (!show) { up->release(); return; }
        const float flip = rhi_->isYUpInNDC() ? -1 : 1;
        if (recorder && framed == recorder.get() && !zebra && !peaking) {
            // The screen shows the film's own frame: nothing is worked out twice. From a place on the screen by way of the
            // sensor to a place in the film.
            Live f = l; f.mirror = false; f.rotate = (l.rotate + recorder->turn()) % 360;
            const auto a = placing(l), b = placing(f);
            const float d = b[0] * b[4] - b[1] * b[3];
            const auto to = [&](float u, float v, int row) { return row ? (b[0] * v - b[3] * u) / d : (b[4] * u - b[1] * v) / d; };
            prepare(shown, "film-show.frag", renderTarget(), { newY->texture.get(), newUv->texture.get() }, false);
            Block k{}; const float v[] = { flip, 0, 0, 0, to(a[0], a[3], 0), to(a[1], a[4], 0), to(a[2] - b[2], a[5] - b[5], 0), 0, to(a[0], a[3], 1), to(a[1], a[4], 1), to(a[2] - b[2], a[5] - b[5], 1), 0 };
            std::memcpy(k.v, v, sizeof v);
            up->updateDynamicBuffer(shown.each[size_t(slot)].block.get(), 0, sizeof k, &k);
            run(cb, shown, renderTarget(), up);
            return;
        }
        prepare(screen, "live.frag", renderTarget(), in, false);
        Block b; fill(b, l, flip, (zebra ? 1 : 0) + (peaking ? 2 : 0), light.texture->pixelSize());
        up->updateDynamicBuffer(screen.each[size_t(slot)].block.get(), 0, sizeof b, &b);
        run(cb, screen, renderTarget(), up);
    }
};

}

QVariantMap CameraView::times()
{
    m_times->counted = 0;
    return { { QStringLiteral("late"), double(m_times->late.exchange(0)) }, { QStringLiteral("gap"), double(m_times->gap.exchange(0)) }, { QStringLiteral("look"), double(m_times->look.load()) }, { QStringLiteral("thorough"), m_times->thorough.load() }, { QStringLiteral("broken"), m_times->broken.load() } };
}

CameraView::CameraView(QQuickItem *parent) : QQuickRhiItem(parent)
{
    connect(this, &CameraView::changed, this, [this] { update(); });
}

void CameraView::setCamera(RimeCamera *c)
{
    if (c == m_camera) return;
    if (m_camera) disconnect(m_camera, nullptr, this, nullptr);
    m_camera = c;
    if (c) for (const auto how : { &RimeCamera::frame, &RimeCamera::changed }) connect(c, how, this, [this] { update(); });
    emit changed();
}

QQuickRhiItemRenderer *CameraView::createRenderer() { return new Renderer; }
