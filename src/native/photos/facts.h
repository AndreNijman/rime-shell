// What a picture's or film's own file says about it, read from its first bytes: nothing is decoded.
#pragma once
#include <QString>

struct Facts {
    int width = 0, height = 0;      // upright, 0 when the file doesn't say
    qint64 taken = 0;               // ms since 1970, 0 when the file doesn't say
    int seconds = 0;                // of a film
};

enum class Kind : quint8 { None, Photo, Raw, Film };

Kind kindOf(const QString &path);
Facts factsOf(const QString &path, Kind kind);
