#include "sound.h"
#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <map>
#include <pipewire/extensions/metadata.h>
#include <pipewire/pipewire.h>
#include <spa/param/audio/format-utils.h>
#include <spa/pod/iter.h>

namespace rime {

struct Sound::Inside {
    struct Node { Inside *in; uint32_t id; pw_proxy *proxy; spa_hook hook{}; Mic mic; std::string serial; };
    Told told;
    pw_thread_loop *loop = nullptr;
    pw_context *context = nullptr;
    pw_core *core = nullptr;
    pw_registry *registry = nullptr;
    pw_proxy *metadata = nullptr;
    spa_hook coreHook{}, registryHook{}, metadataHook{};
    std::map<uint32_t, std::unique_ptr<Node>> nodes;
    std::string usual, wanted;
    bool on = false, two = false;
    struct Line {
        Inside *in; bool beside;
        pw_stream *stream = nullptr;
        spa_hook hook{};
        std::string from; int wanted = 0; bool own = false;
        std::atomic<int> channels{ 0 };
        std::atomic<float> loud[2]{ 0, 0 };
    };
    Line line{ this, false }, along{ this, true };

    struct Held { pw_thread_loop *l; explicit Held(pw_thread_loop *l) : l(l) { pw_thread_loop_lock(l); } ~Held() { pw_thread_loop_unlock(l); } };

    static const char *get(const spa_dict *d, const char *key) { const char *v = d ? spa_dict_lookup(d, key) : nullptr; return v ? v : ""; }

    const Node *chosen() const
    {
        const auto find = [&](const std::string &name) -> const Node * { for (const auto &[id, n] : nodes) if (!name.empty() && n->mic.id == name) return n.get(); return nullptr; };
        if (const Node *n = find(wanted)) return n;
        if (const Node *n = find(usual)) return n;
        return nodes.empty() ? nullptr : nodes.begin()->second.get();
    }
    const Node *own() const
    {
        const Node *best = nullptr;
        for (const auto &[id, n] : nodes) if (!n->mic.outside && (!best || n->mic.rank > best->mic.rank)) best = n.get();
        return best;
    }

    // ── What there is ───────────────────────────────────────────────────────
    static void nodeInfo(void *data, const pw_node_info *info)
    {
        auto *n = static_cast<Node *>(data);
        if (info->change_mask & PW_NODE_CHANGE_MASK_PROPS && info->props) {
            const int c = std::atoi(get(info->props, "audio.channels")), r = std::atoi(get(info->props, "audio.rate"));
            if (c > 0) n->mic.channels = c;
            if (r > 0) n->mic.rate = r;
            if (std::strcmp(get(info->props, "device.api"), "bluez5") == 0) n->mic.bluetooth = n->mic.outside = true;
            if (std::strcmp(get(info->props, "device.bus"), "usb") == 0) n->mic.outside = true;
            if (const int rank = std::atoi(get(info->props, "priority.session"))) n->mic.rank = rank;
        }
        if (info->change_mask & PW_NODE_CHANGE_MASK_PARAMS)
            for (uint32_t i = 0; i < info->n_params; i++)
                if ((info->params[i].id == SPA_PARAM_EnumFormat || info->params[i].id == SPA_PARAM_Format) && info->params[i].flags & SPA_PARAM_INFO_READ)
                    pw_node_enum_params(reinterpret_cast<pw_node *>(n->proxy), 0, info->params[i].id, 0, 16, nullptr);
        n->in->changed();
    }
    static void nodeParam(void *data, int, uint32_t id, uint32_t, uint32_t, const spa_pod *p)
    {
        auto *n = static_cast<Node *>(data);
        const auto most = [&](uint32_t key) {
            const spa_pod_prop *prop = p ? spa_pod_find_prop(p, nullptr, key) : nullptr;
            if (!prop) return 0;
            uint32_t count = 0, choice = 0;
            const spa_pod *v = spa_pod_get_values(&prop->value, &count, &choice);
            if (!v || v->type != SPA_TYPE_Int || !count) return 0;
            const auto *i = static_cast<const int32_t *>(SPA_POD_BODY_CONST(v));
            // A range ends with a number that means "any": its first is the one it likes.
            return choice == SPA_CHOICE_Enum ? *std::max_element(i, i + count) : i[0];
        };
        const int c = most(SPA_FORMAT_AUDIO_channels), r = most(SPA_FORMAT_AUDIO_rate);
        if (c > 0 && c <= 64 && (id == SPA_PARAM_Format || !n->mic.channels)) n->mic.channels = c;
        if (r > 0 && (id == SPA_PARAM_Format || !n->mic.rate)) n->mic.rate = r;
        n->in->changed();
    }
    static int metadataProperty(void *data, uint32_t, const char *key, const char *, const char *value)
    {
        auto *in = static_cast<Inside *>(data);
        if (!key || std::strcmp(key, "default.audio.source") != 0) return 0;
        // {"name":"..."}: node names have no quotes in them.
        in->usual.clear();
        if (const char *at = value ? std::strstr(value, "\"name\"") : nullptr)
            if (const char *from = std::strchr(at + 6, '"')) if (const char *to = std::strchr(from + 1, '"')) in->usual.assign(from + 1, to);
        in->changed();
        return 0;
    }
    static void added(void *data, uint32_t id, uint32_t, const char *type, uint32_t, const spa_dict *props)
    {
        static const pw_node_events nodeEvents = [] { pw_node_events e{}; e.version = PW_VERSION_NODE_EVENTS; e.info = nodeInfo; e.param = nodeParam; return e; }();
        static const pw_metadata_events metadataEvents = [] { pw_metadata_events e{}; e.version = PW_VERSION_METADATA_EVENTS; e.property = metadataProperty; return e; }();
        auto *in = static_cast<Inside *>(data);
        if (std::strcmp(type, PW_TYPE_INTERFACE_Metadata) == 0 && std::strcmp(get(props, "metadata.name"), "default") == 0 && !in->metadata) {
            in->metadata = static_cast<pw_proxy *>(pw_registry_bind(in->registry, id, type, PW_VERSION_METADATA, 0));
            if (in->metadata) pw_metadata_add_listener(reinterpret_cast<pw_metadata *>(in->metadata), &in->metadataHook, &metadataEvents, in);
            return;
        }
        if (std::strcmp(type, PW_TYPE_INTERFACE_Node) != 0) return;
        const std::string cls = get(props, PW_KEY_MEDIA_CLASS);
        if (cls != "Audio/Source" && cls != "Audio/Source/Virtual" && cls != "Audio/Duplex") return;
        auto n = std::make_unique<Node>();
        n->in = in; n->id = id; n->mic.id = get(props, PW_KEY_NODE_NAME);
        n->mic.title = get(props, PW_KEY_NODE_DESCRIPTION);
        if (n->mic.title.empty()) n->mic.title = get(props, PW_KEY_NODE_NICK);
        if (n->mic.title.empty()) n->mic.title = n->mic.id;
        n->mic.bluetooth = n->mic.outside = n->mic.id.rfind("bluez_", 0) == 0;
        if (n->mic.bluetooth && n->mic.title == n->mic.id) n->mic.title = "Bluetooth microphone";      // the name has the device's address in it
        n->serial = get(props, PW_KEY_OBJECT_SERIAL);
        n->proxy = static_cast<pw_proxy *>(pw_registry_bind(in->registry, id, type, PW_VERSION_NODE, 0));
        if (!n->proxy) return;
        Node *raw = n.get();
        in->nodes[id] = std::move(n);
        pw_node_add_listener(reinterpret_cast<pw_node *>(raw->proxy), &raw->hook, &nodeEvents, raw);
        in->changed();
    }
    static void removed(void *data, uint32_t id)
    {
        auto *in = static_cast<Inside *>(data);
        const auto n = in->nodes.find(id);
        if (n == in->nodes.end()) return;
        spa_hook_remove(&n->second->hook); pw_proxy_destroy(n->second->proxy);
        in->nodes.erase(n);
        in->changed();
    }
    void changed() { tend(); if (told.mics) told.mics(); }

    // ── What is heard ───────────────────────────────────────────────────────
    static void heard(void *data)
    {
        auto *l = static_cast<Line *>(data);
        Inside *in = l->in;
        pw_buffer *b = pw_stream_dequeue_buffer(l->stream);
        if (!b) return;
        const spa_data &d = b->buffer->datas[0];
        const int ch = l->channels;
        if (d.data && ch > 0) {
            const auto offset = std::min(d.chunk->offset, d.maxsize), size = std::min(d.chunk->size, d.maxsize - offset);
            const auto *s = reinterpret_cast<const float *>(static_cast<const uint8_t *>(d.data) + offset);
            const size_t frames = size / sizeof(float) / size_t(ch);
            for (int c = 0; c < ch && c < 2; c++) {
                float top = l->loud[c];
                for (size_t i = 0; i < frames; i++) top = std::max(top, std::fabs(s[i * size_t(ch) + size_t(c)]));
                l->loud[c] = top;
            }
            // PipeWire knows how long the sound took to get here, Bluetooth included, as far as the other end says so.
            pw_time t{};
            pw_stream_get_time_n(l->stream, &t, sizeof t);
            int64_t ns = b->time ? int64_t(b->time) : t.now;      // when this piece came, not when there was time for it
            if (!ns) { timespec now; ::clock_gettime(CLOCK_MONOTONIC, &now); ns = int64_t(now.tv_sec) * 1000000000 + now.tv_nsec; }
            else if (t.rate.denom) ns -= int64_t(double(t.delay) * t.rate.num / t.rate.denom * 1e9);
            ns -= int64_t(frames) * 1000000000 / kRate;
            if (frames && in->told.heard) in->told.heard({ s, frames, ch, ns, l->own, l->beside });
        }
        pw_stream_queue_buffer(l->stream, b);
    }
    static void format(void *data, uint32_t id, const spa_pod *p)
    {
        spa_audio_info_raw i{};
        if (id == SPA_PARAM_Format && p && spa_format_audio_raw_parse(p, &i) >= 0) static_cast<Line *>(data)->channels = int(i.channels);
    }
    static void state(void *data, pw_stream_state, pw_stream_state now, const char *error)
    {
        const auto *l = static_cast<Line *>(data);
        Inside *in = l->in;
        if (now == PW_STREAM_STATE_ERROR && !l->beside && in->told.failed) in->told.failed(error ? error : "The microphone stopped.");
    }
    static void close(Line &l)
    {
        if (l.stream) { spa_hook_remove(&l.hook); pw_stream_destroy(l.stream); }
        l.stream = nullptr; l.from.clear(); l.wanted = 0; l.channels = 0; l.loud[0] = 0; l.loud[1] = 0;
    }
    // The stream fits what is wanted and what is there: earbuds may come and go while the camera is open.
    void tend()
    {
        const Node *n = on ? chosen() : nullptr, *mine = own();
        open(line, n, n && n == mine);
        open(along, n && two && n != mine ? mine : nullptr, true);
    }
    void open(Line &l, const Node *n, bool isOwn)
    {
        const int ch = n ? std::clamp(n->mic.channels, 0, 2) : 0;
        if (!n || !ch) { if (l.stream) close(l); return; }      // how many channels it has is about to be told
        l.own = isOwn;
        if (l.stream && l.from == n->mic.id && l.wanted == ch) return;
        close(l);
        l.from = n->mic.id; l.wanted = ch;
        l.stream = pw_stream_new(core, "Camera", pw_properties_new(PW_KEY_MEDIA_TYPE, "Audio", PW_KEY_MEDIA_CATEGORY, "Capture", PW_KEY_MEDIA_ROLE, "Production",
            PW_KEY_APP_NAME, "Camera", PW_KEY_APP_ID, "org.rimeos.Camera", PW_KEY_TARGET_OBJECT, n->serial.empty() ? n->mic.id.c_str() : n->serial.c_str(), PW_KEY_NODE_LATENCY, "2048/48000", nullptr));
        if (!l.stream) return;
        static const pw_stream_events events = [] { pw_stream_events e{}; e.version = PW_VERSION_STREAM_EVENTS; e.process = heard; e.param_changed = format; e.state_changed = state; return e; }();
        pw_stream_add_listener(l.stream, &l.hook, &events, &l);
        uint8_t room[1024]; spa_pod_builder b; spa_pod_builder_init(&b, room, sizeof room);
        spa_audio_info_raw i{};
        i.format = SPA_AUDIO_FORMAT_F32; i.rate = kRate; i.channels = uint32_t(ch);
        i.position[0] = ch == 1 ? SPA_AUDIO_CHANNEL_MONO : SPA_AUDIO_CHANNEL_FL; i.position[1] = SPA_AUDIO_CHANNEL_FR;
        const spa_pod *params[1] = { spa_format_audio_raw_build(&b, SPA_PARAM_EnumFormat, &i) };
        pw_stream_connect(l.stream, PW_DIRECTION_INPUT, PW_ID_ANY, pw_stream_flags(PW_STREAM_FLAG_AUTOCONNECT | PW_STREAM_FLAG_MAP_BUFFERS), params, 1);
    }
};

Sound::Sound(Told t) : in(std::make_unique<Inside>())
{
    in->told = std::move(t);
    pw_init(nullptr, nullptr);
    in->loop = pw_thread_loop_new("camera-sound", nullptr);
    if (!in->loop) return;
    in->context = pw_context_new(pw_thread_loop_get_loop(in->loop), nullptr, 0);
    if (pw_thread_loop_start(in->loop) < 0 || !in->context) return;
    const Inside::Held held(in->loop);
    in->core = pw_context_connect(in->context, nullptr, 0);
    if (!in->core) return;      // no sound here: films are silent
    in->registry = pw_core_get_registry(in->core, PW_VERSION_REGISTRY, 0);
    static const pw_registry_events events = [] { pw_registry_events e{}; e.version = PW_VERSION_REGISTRY_EVENTS; e.global = Inside::added; e.global_remove = Inside::removed; return e; }();
    pw_registry_add_listener(in->registry, &in->registryHook, &events, in.get());
}

Sound::~Sound()
{
    if (!in->loop) return;
    {
        const Inside::Held held(in->loop);
        in->told = {};
        Inside::close(in->line); Inside::close(in->along);
        for (auto &[id, n] : in->nodes) { spa_hook_remove(&n->hook); pw_proxy_destroy(n->proxy); }
        in->nodes.clear();
        if (in->metadata) { spa_hook_remove(&in->metadataHook); pw_proxy_destroy(in->metadata); }
        if (in->registry) { spa_hook_remove(&in->registryHook); pw_proxy_destroy(reinterpret_cast<pw_proxy *>(in->registry)); }
        if (in->core) pw_core_disconnect(in->core);
    }
    pw_thread_loop_stop(in->loop);
    if (in->context) pw_context_destroy(in->context);
    pw_thread_loop_destroy(in->loop);
}

std::vector<Mic> Sound::mics() const
{
    std::vector<Mic> out;
    if (!in->loop) return out;
    const Inside::Held held(in->loop);
    for (const auto &[id, n] : in->nodes) { out.push_back(n->mic); out.back().normal = n->mic.id == in->usual; }
    return out;
}
void Sound::listen(const std::string &id) { if (!in->core) return; const Inside::Held held(in->loop); in->wanted = id; in->on = true; in->tend(); }
void Sound::stop() { if (!in->core) return; const Inside::Held held(in->loop); in->on = false; in->tend(); }
void Sound::beside(bool on) { if (!in->core) return; const Inside::Held held(in->loop); in->two = on; in->tend(); }
std::string Sound::from() const { if (!in->core) return {}; const Inside::Held held(in->loop); return in->line.from; }
bool Sound::listening() const { return in->line.channels > 0; }
int Sound::channels() const { return in->line.channels; }
std::array<float, 2> Sound::loudest() { const int c = in->line.channels; const float l = in->line.loud[0].exchange(0), r = in->line.loud[1].exchange(0); return { l, c > 1 ? r : l }; }

}
