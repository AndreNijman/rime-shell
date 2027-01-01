// Just enough JSON to read a burst's description, so that the picture maker needs no Qt and is the same program everywhere.
#pragma once
#include <cmath>
#include <cstdlib>
#include <map>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

namespace rime {

class Json {
public:
    enum class Kind { Nothing, Truth, Number, Text, List, Object };
    Kind kind = Kind::Nothing;
    bool truth = false; double number = 0; std::string text;
    std::vector<Json> list; std::map<std::string, Json, std::less<>> object;

    static Json read(std::string_view s)
    {
        Reader r{ s };
        Json j = r.value(0);
        r.space();
        if (!r.s.empty()) throw std::runtime_error("the description is not JSON");
        return j;
    }
    // What isn't there is Nothing, and every question to that gets the usual answer.
    const Json &operator[](std::string_view name) const { static const Json none; const auto i = object.find(name); return i == object.end() ? none : i->second; }
    bool has(std::string_view name) const { return object.find(name) != object.end(); }
    double real(double usual = 0) const { return kind == Kind::Number ? number : usual; }
    int whole(int usual = 0) const { return kind == Kind::Number && std::fabs(number) < 2e9 && number == std::floor(number) ? int(number) : usual; }
    bool yes() const { return kind == Kind::Truth && truth; }
    std::string words(const std::string &usual = {}) const { return kind == Kind::Text ? text : usual; }

private:
    struct Reader {
        std::string_view s;
        [[noreturn]] static void bad() { throw std::runtime_error("the description is not JSON"); }
        void space() { while (!s.empty() && (s[0] == ' ' || s[0] == '\n' || s[0] == '\t' || s[0] == '\r')) s.remove_prefix(1); }
        char next() { if (s.empty()) bad(); const char c = s[0]; s.remove_prefix(1); return c; }
        bool word(std::string_view w) { if (s.substr(0, w.size()) != w) return false; s.remove_prefix(w.size()); return true; }
        unsigned hex() { unsigned v = 0; for (int i = 0; i < 4; i++) { const char c = next(); v = v * 16 + unsigned(c >= '0' && c <= '9' ? c - '0' : (c | 32) >= 'a' && (c | 32) <= 'f' ? (c | 32) - 'a' + 10 : (bad(), 0)); } return v; }
        std::string quoted()
        {
            std::string o;
            for (;;) {
                const char c = next();
                if (c == '"') return o;
                if (c != '\\') { o += c; continue; }
                switch (const char e = next()) {
                case 'n': o += '\n'; break; case 't': o += '\t'; break; case 'r': o += '\r'; break; case 'b': o += '\b'; break; case 'f': o += '\f'; break;
                case 'u': {
                    unsigned v = hex();
                    if (v >= 0xd800 && v < 0xdc00) { if (!word("\\u")) bad(); const unsigned w = hex(); if (w < 0xdc00 || w > 0xdfff) bad(); v = 0x10000 + ((v - 0xd800) << 10) + (w - 0xdc00); }
                    if (v < 0x80) o += char(v);
                    else if (v < 0x800) { o += char(0xc0 | v >> 6); o += char(0x80 | (v & 63)); }
                    else if (v < 0x10000) { o += char(0xe0 | v >> 12); o += char(0x80 | (v >> 6 & 63)); o += char(0x80 | (v & 63)); }
                    else { o += char(0xf0 | v >> 18); o += char(0x80 | (v >> 12 & 63)); o += char(0x80 | (v >> 6 & 63)); o += char(0x80 | (v & 63)); }
                    break;
                }
                case '"': case '\\': case '/': o += e; break;
                default: bad();
                }
            }
        }
        Json value(int deep)
        {
            if (deep > 32) bad();
            space();
            Json j;
            if (s.empty()) bad();
            if (word("{")) {
                j.kind = Kind::Object; space();
                if (word("}")) return j;
                do { space(); if (next() != '"') bad(); std::string name = quoted(); space(); if (next() != ':') bad(); j.object.insert_or_assign(std::move(name), value(deep + 1)); space(); } while (word(","));
                if (next() != '}') bad();
            } else if (word("[")) {
                j.kind = Kind::List; space();
                if (word("]")) return j;
                do { j.list.push_back(value(deep + 1)); space(); } while (word(","));
                if (next() != ']') bad();
            } else if (word("\"")) { j.kind = Kind::Text; j.text = quoted(); }
            else if (word("true")) { j.kind = Kind::Truth; j.truth = true; }
            else if (word("false")) j.kind = Kind::Truth;
            else if (!word("null")) {
                size_t n = 0; while (n < s.size() && ((s[n] >= '0' && s[n] <= '9') || s[n] == '-' || s[n] == '+' || s[n] == '.' || s[n] == 'e' || s[n] == 'E')) n++;
                if (!n || n > 60) bad();
                const std::string w(s.substr(0, n)); char *end = nullptr;
                j.kind = Kind::Number; j.number = std::strtod(w.c_str(), &end);
                if (*end || !std::isfinite(j.number)) bad();
                s.remove_prefix(n);
            }
            return j;
        }
    };
};

}
