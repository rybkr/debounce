#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <limits>
#include <string>
#include <string_view>
#include <vector>

namespace {

struct Entry {
    std::string type;
    std::string path;
    std::vector<char> data;
};

void WriteBE32(std::ofstream &out, uint32_t value) {
    char bytes[4] = {
        static_cast<char>((value >> 24) & 0xff),
        static_cast<char>((value >> 16) & 0xff),
        static_cast<char>((value >> 8) & 0xff),
        static_cast<char>(value & 0xff),
    };
    out.write(bytes, sizeof(bytes));
}

bool ReadFile(const std::string &path, std::vector<char> *out) {
    std::ifstream file(path, std::ios::binary);
    if (!file.is_open()) {
        std::fprintf(stderr, "failed to open %s\n", path.c_str());
        return false;
    }

    file.seekg(0, std::ios::end);
    const std::streamoff size = file.tellg();
    if (size < 0 || size > std::numeric_limits<uint32_t>::max()) {
        std::fprintf(stderr, "invalid file size for %s\n", path.c_str());
        return false;
    }
    file.seekg(0, std::ios::beg);

    out->resize(static_cast<size_t>(size));
    if (!out->empty()) {
        file.read(out->data(), static_cast<std::streamsize>(out->size()));
    }

    if (!file.good() && !file.eof()) {
        std::fprintf(stderr, "failed to read %s\n", path.c_str());
        return false;
    }

    return true;
}

bool LooksLikePng(const std::vector<char> &data) {
    constexpr unsigned char signature[] = {0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'};
    if (data.size() < sizeof(signature)) {
        return false;
    }

    for (size_t i = 0; i < sizeof(signature); i++) {
        if (static_cast<unsigned char>(data[i]) != signature[i]) {
            return false;
        }
    }
    return true;
}

bool LoadEntries(int argc, char **argv, std::vector<Entry> *entries) {
    for (int index = 2; index < argc; index += 2) {
        Entry entry;
        entry.type = argv[index];
        entry.path = argv[index + 1];

        if (entry.type.size() != 4) {
            std::fprintf(stderr, "invalid icns entry type: %s\n", entry.type.c_str());
            return false;
        }

        if (!ReadFile(entry.path, &entry.data)) {
            return false;
        }
        if (!LooksLikePng(entry.data)) {
            std::fprintf(stderr, "%s is not a png\n", entry.path.c_str());
            return false;
        }
        if (entry.data.size() > std::numeric_limits<uint32_t>::max() - 8) {
            std::fprintf(stderr, "%s is too large for an icns entry\n", entry.path.c_str());
            return false;
        }

        entries->push_back(std::move(entry));
    }

    return true;
}

bool WriteIcns(const std::string &output_path, const std::vector<Entry> &entries) {
    uint64_t total_size = 8;
    for (const Entry &entry : entries) {
        total_size += 8 + entry.data.size();
    }
    if (total_size > std::numeric_limits<uint32_t>::max()) {
        std::fprintf(stderr, "icns file is too large\n");
        return false;
    }

    std::ofstream out(output_path, std::ios::binary | std::ios::trunc);
    if (!out.is_open()) {
        std::fprintf(stderr, "failed to open %s for writing\n", output_path.c_str());
        return false;
    }

    out.write("icns", 4);
    WriteBE32(out, static_cast<uint32_t>(total_size));

    for (const Entry &entry : entries) {
        out.write(entry.type.data(), 4);
        WriteBE32(out, static_cast<uint32_t>(8 + entry.data.size()));
        out.write(entry.data.data(), static_cast<std::streamsize>(entry.data.size()));
    }

    if (!out.good()) {
        std::fprintf(stderr, "failed to write %s\n", output_path.c_str());
        return false;
    }

    return true;
}

} // namespace

int main(int argc, char **argv) {
    if (argc < 4 || argc % 2 != 0) {
        std::fprintf(stderr, "usage: %s output.icns type input.png [type input.png ...]\n", argv[0]);
        return 2;
    }

    std::vector<Entry> entries;
    if (!LoadEntries(argc, argv, &entries)) {
        return 1;
    }

    return WriteIcns(argv[1], entries) ? 0 : 1;
}
