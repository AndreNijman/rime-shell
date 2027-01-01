// Films and the live picture where the system gives finished pictures, as Android does: noise taken out along the movement,
// then the look, the marks and the card it is shown on. OpenGL ES 3.0, on whichever context is current. Nothing of Android in
// it, so that a PC can measure it (tests/camera/glass-bench.cpp).
#pragma once
#include "photo.h"
#include <GLES3/gl3.h>
#include <string>

namespace rime {

class Glass {
public:
    ~Glass();
    // All of it on the GL thread. "" or what went wrong. `phone`: pictures come from a camera, and it has to be able to read those.
    std::string begin(bool phone = false);
    // Why the noise can't be taken out with this chip, or "".
    const std::string &lacks() const { return lacks_; }
    // A new picture of w x h. `external`: a camera's own kind of texture. `place`: where its corners lie, as SurfaceTexture
    // says it, column by column.
    struct Input { GLuint texture = 0; bool external = false; std::array<float, 16> place{ 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 }; int w = 0, h = 0;
        int apart = 1;                                   // 2 where each pixel's colours were filled in from its neighbours'
        std::array<float, 3> hand{ 0, 0, 0 };      // how all of it moved since the last one, in parts of it, and what noise makes of a fit; 0: not known
    };
    // strength 0: as it is. Otherwise how much is taken for noise, 1 being what is measured.
    void picture(const Input &in, float strength, int most = 24);
    void forget() { have = 0; }       // the next picture has nothing to do with the last
    void look(const Cube &c);         // n = 0: none
    struct Show {
        int x = 0, y = 0, w = 0, h = 0;                  // where in the framebuffer
        std::array<float, 4> part{ 0, 0, 1, 1 };      // what of the picture: left, top, width, height
        int turn = 0; bool mirror = false;              // clockwise
        float strength = 1, corner = 0;                 // the look's; the card's corners in pixels
        std::array<float, 3> round{ 0, 0, 0 };          // what is round the card
        bool zebra = false, peaking = false, flip = false;
        float dim = 1;
    };
    void show(const Show &s) const;
    // As `s` shows it, in w x h: rows from the top, four bytes a pixel. For the looks' small pictures and the chart.
    void read(Show s, int w, int h, uint8_t *to);
    std::array<float, 8> noise() const { return hiss; }      // variance, dark to light
    // For tests: where each part was said to have been, x and y in pixels.
    std::vector<float> followed(int &w, int &h) const;
private:
    struct Target { GLuint texture = 0, buffer = 0; int w = 0, h = 0; };
    GLint upside = -1;
    GLuint program(const char *name, const std::string &body, std::string &wrong, const char *more = "");
    void size(Target &t, int w, int h, GLenum format, GLenum filter);
    void drop(Target &t);
    void draw(GLuint p, const Target &into, std::initializer_list<GLuint> textures, const std::vector<float> &block);
    void block(const std::vector<float> &v) const;
    void measure();
    GLuint fromCamera = 0, fromPicture = 0, small = 0, motion = 0, polish = 0, hisses = 0, quiet = 0, rest = 0, out = 0, vertices = 0, uniforms = 0, table = 0;
    Target now, last, still[2], quarter[2], tiny[2], coarse, fine, exact[2], found, little, clean;
    GLuint reader = 0; bool asked = false;
    std::string lacks_;
    int have = 0, flip = 0, size_ = 0; bool calmed = false;
    std::array<float, 3> low{ 0, 0, 0 }, high{ 1, 1, 1 };
    std::array<float, 8> hiss{}; bool measured = false;
};

}
