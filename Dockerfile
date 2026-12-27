FROM ubuntu:24.04 AS assembler

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl g++ make xz-utils \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /tmp/sjasmplus
RUN curl -fsSL --retry 3 -o source.tar.xz \
        https://github.com/z00m128/sjasmplus/releases/download/v1.24.1/sjasmplus-1.24.1-src.tar.xz \
    && tar -xJf source.tar.xz --strip-components=1 \
    && make -j"$(nproc)"

FROM ubuntu:24.04

RUN apt-get update \
    && apt-get install -y --no-install-recommends libstdc++6 python3 \
    && rm -rf /var/lib/apt/lists/*

COPY --from=assembler /tmp/sjasmplus/sjasmplus /usr/local/bin/sjasmplus

ENV SJASMPLUS=/usr/local/bin/sjasmplus \
    PYTHONDONTWRITEBYTECODE=1

WORKDIR /specdrum
CMD ["python3", "tools/build.py"]
