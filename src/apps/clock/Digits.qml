import QtQuick
import "../../mobile"

// Rime's tall numerals as the apps have them: half as wide as they are tall.
TallDigits {
    wide: height * 0.48; stroke: height * 0.11; gap: height * 0.075
    ink: Look.ink; after: Look.accent
}
