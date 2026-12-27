#include "sounds.h"

#include <QTest>

#include <algorithm>
#include <cmath>

class SoundTests : public QObject {
    Q_OBJECT

private slots:
    void soundsAreQuietShortAndEndInSilence()
    {
        for (const std::string &name : soundNames()) {
            const std::vector<float> samples = renderSound(name);
            QVERIFY2(!samples.empty(), name.c_str());
            QVERIFY2(samples.size() < size_t(kSampleRate), name.c_str());
            float peak = 0;
            for (const float sample : samples)
                peak = std::max(peak, std::abs(sample));
            QVERIFY2(peak > 0.03f && peak < 0.25f, name.c_str());
            QVERIFY2(std::abs(samples.front()) < 0.001f && std::abs(samples.back()) < 0.001f, name.c_str());
        }
    }

    void movingIsShorterThanItsRepeat() { QVERIFY(renderSound("move").size() < size_t(kSampleRate) / 10); }

    void unknownIsEmpty() { QVERIFY(renderSound("nothing").empty()); }
};

QTEST_GUILESS_MAIN(SoundTests)
#include "sound_tests.moc"
