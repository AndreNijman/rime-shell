#include "view.h"
#include "film.h"
#include <QFile>
#include <QFloat16>
#include <rhi/qrhi.h>

using namespace rime;

namespace {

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
    };
    struct Pass {
        std::unique_ptr<QRhiBuffer> block;
        std::unique_ptr<QRhiShaderResourceBindings> binds;
        std::unique_ptr<QRhiGraphicsPipeline> pipe;
        QList<QRhiTexture *> bound; QRhiRenderPassDescriptor *made = nullptr;
    };

    QRhi *rhi_ = nullptr;
    std::unique_ptr<QRhiSampler> linear, nearest;
    std::unique_ptr<QRhiTexture> raw, around, look;
    Target light, film, luma, chroma;
    Pass unpack, whole, screen, filmed, y, uv;
    bool wasWhole = false;
    std::shared_ptr<const Shown> now;
    std::shared_ptr<const Look> lookIn;
    uint32_t drawn = 0;
    bool zebra = false, peaking = false;
    std::shared_ptr<Film> recorder;
    std::shared_ptr<std::atomic<int>> counter;
    // An upload may read a frame's memory until the GPU has it.
    std::shared_ptr<const Shown> keep[3]; int turn = 0;

    void prepare(Pass &p, const char *frag, QRhiRenderTarget *to, const QList<QRhiTexture *> &textures, bool exact)
    {
        if (!p.block) { p.block.reset(rhi_->newBuffer(QRhiBuffer::Dynamic, QRhiBuffer::UniformBuffer, sizeof(Block))); p.block->create(); }
        if (p.bound != textures) {
            p.binds.reset(rhi_->newShaderResourceBindings());
            QList<QRhiShaderResourceBinding> b{ QRhiShaderResourceBinding::uniformBuffer(0, QRhiShaderResourceBinding::VertexStage | QRhiShaderResourceBinding::FragmentStage, p.block.get()) };
            for (int i = 0; i < textures.size(); i++) b << QRhiShaderResourceBinding::sampledTexture(i + 1, QRhiShaderResourceBinding::FragmentStage, textures[i], exact ? nearest.get() : linear.get());
            p.binds->setBindings(b.cbegin(), b.cend());
            p.binds->create();
            p.bound = textures; p.pipe.reset();
        }
        if (!p.pipe || p.made != to->renderPassDescriptor()) {
            p.pipe.reset(rhi_->newGraphicsPipeline());
            p.pipe->setShaderStages({ { QRhiShaderStage::Vertex, shader("fill.vert") }, { QRhiShaderStage::Fragment, shader(frag) } });
            p.pipe->setVertexInputLayout({});
            p.pipe->setShaderResourceBindings(p.binds.get());
            p.pipe->setRenderPassDescriptor(to->renderPassDescriptor());
            p.pipe->setSampleCount(to->sampleCount());
            p.pipe->create();
            p.made = to->renderPassDescriptor();
        }
    }
    void run(QRhiCommandBuffer *cb, Pass &p, QRhiRenderTarget *to, QRhiResourceUpdateBatch *before = nullptr, QRhiResourceUpdateBatch *after = nullptr)
    {
        cb->beginPass(to, Qt::black, { 1.0f, 0 }, before);
        cb->setGraphicsPipeline(p.pipe.get());
        cb->setViewport({ 0, 0, float(to->pixelSize().width()), float(to->pixelSize().height()) });
        cb->setShaderResources(p.binds.get());
        cb->draw(3);
        cb->endPass(after);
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

    void initialize(QRhiCommandBuffer *) override
    {
        if (rhi_ == rhi()) return;
        rhi_ = rhi();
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
        zebra = item->zebra(); peaking = item->peaking();
        now = camera ? camera->shown() : nullptr;
        recorder = camera ? camera->film() : nullptr;
    }
    void render(QRhiCommandBuffer *cb) override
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
        const bool all = recorder || have < want * 0.7f;
        if (fresh || wasWhole != all) {
            const QSize packed(v.stride, v.height);
            if (!raw || raw->pixelSize() != packed) { raw.reset(rhi_->newTexture(QRhiTexture::R8, packed)); raw->create(); }
            keep[turn] = now; turn = (turn + 1) % 3;
            QRhiTextureSubresourceUploadDescription d(QByteArray::fromRawData(reinterpret_cast<const char *>(v.data), qsizetype(v.stride) * v.height));
            d.setDataStride(quint32(v.stride));
            up->uploadTexture(raw.get(), QRhiTextureUploadEntry(0, 0, d));
            std::array<qfloat16, size_t(Measured::kW) * Measured::kH> a;
            for (size_t i = 0; i < a.size(); i++) a[i] = qfloat16(l.around[i]);
            up->uploadTexture(around.get(), QRhiTextureUploadEntry(0, 0, QRhiTextureSubresourceUploadDescription(a.data(), quint32(sizeof a))));
            light.make(rhi_, rhi_->isTextureFormatSupported(QRhiTexture::RGB10A2, QRhiTexture::RenderTarget) ? QRhiTexture::RGB10A2 : QRhiTexture::RGBA8, all ? sensor : sensor / 2);
            Pass &p = all ? whole : unpack;
            prepare(p, all ? "full.frag" : "quad.frag", light.to.get(), { raw.get() }, true);
            int red = 0; for (int i = 0; i < 4; i++) if (v.cfa[size_t(i)] == 0) red = i;
            Block b{}; const float s[] = { 1, 0, 0, 0, float(v.width), float(v.height), 0, 0, v.black, 1 / (v.white - v.black), 0, 0, float(red % 2), float(red / 2), 0, 0 };
            std::memcpy(b.v, s, sizeof s);
            up->updateDynamicBuffer(p.block.get(), 0, sizeof b, &b);
            run(cb, p, light.to.get(), up);
            up = rhi_->nextResourceUpdateBatch();
            wasWhole = all;
        }
        if (!look || lookIn != l.look) {
            lookIn = l.look;
            const bool any = lookIn && lookIn->cube.n;
            const int n = any ? lookIn->cube.n : 1;
            if (!look || look->pixelSize() != QSize(n * n, n)) { look.reset(rhi_->newTexture(QRhiTexture::RGBA8, QSize(n * n, n))); look->create(); }
            const std::vector<uint32_t> a = any ? atlas(lookIn->cube) : std::vector<uint32_t>{ 0xff000000u };
            up->uploadTexture(look.get(), QRhiTextureUploadEntry(0, 0, QRhiTextureSubresourceUploadDescription(a.data(), quint32(a.size() * 4))));
        }
        const QList<QRhiTexture *> in{ light.texture.get(), around.get(), look.get() };

        if (recorder && fresh) {
            Live f = l;
            f.mirror = false; f.rotate = (l.rotate + recorder->turn()) % 360;
            const QSize size(recorder->width(), recorder->height());
            film.make(rhi_, QRhiTexture::RGBA8, size);
            luma.make(rhi_, QRhiTexture::R8, size, QRhiTexture::UsedAsTransferSource);
            chroma.make(rhi_, QRhiTexture::RG8, size / 2, QRhiTexture::UsedAsTransferSource);
            prepare(filmed, "live.frag", film.to.get(), in, false);
            prepare(y, "luma.frag", luma.to.get(), { film.texture.get() }, false);
            prepare(uv, "chroma.frag", chroma.to.get(), { film.texture.get() }, false);
            Block b; fill(b, f, 1, 0, light.texture->pixelSize());
            up->updateDynamicBuffer(filmed.block.get(), 0, sizeof b, &b);
            up->updateDynamicBuffer(y.block.get(), 0, 16, b.v); up->updateDynamicBuffer(uv.block.get(), 0, 16, b.v);
            run(cb, filmed, film.to.get(), up); up = rhi_->nextResourceUpdateBatch();
            // Both come back when the GPU is done with them, in order.
            struct Back { QRhiReadbackResult y, uv; };
            auto *back = new Back;
            const std::shared_ptr<Film> to = recorder; const int64_t ns = now->raw.ns;
            back->uv.completed = [back, to, ns] { to->picture(ns, back->y.data, back->uv.data); delete back; };
            QRhiResourceUpdateBatch *a = rhi_->nextResourceUpdateBatch(), *c = rhi_->nextResourceUpdateBatch();
            a->readBackTexture(QRhiReadbackDescription(luma.texture.get()), &back->y);
            c->readBackTexture(QRhiReadbackDescription(chroma.texture.get()), &back->uv);
            run(cb, y, luma.to.get(), nullptr, a);
            run(cb, uv, chroma.to.get(), nullptr, c);
        }

        prepare(screen, "live.frag", renderTarget(), in, false);
        Block b; fill(b, l, rhi_->isYUpInNDC() ? -1 : 1, (zebra ? 1 : 0) + (peaking ? 2 : 0), light.texture->pixelSize());
        up->updateDynamicBuffer(screen.block.get(), 0, sizeof b, &b);
        run(cb, screen, renderTarget(), up);
        if (fresh) ++*counter;
        drawn = now->serial;
    }
};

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
    if (c) connect(c, &RimeCamera::frame, this, [this] { update(); });
    emit changed();
}

QQuickRhiItemRenderer *CameraView::createRenderer() { return new Renderer; }
