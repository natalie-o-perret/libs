/*
 * Optional one-process media CLI backend. The parent resolves the local file,
 * limits captured output and owns the deadline. We also check the file and
 * bounds here. An empty successful response asks the parent to use its normal
 * FFmpeg path for formats that require filtering or resampling.
 */
#define _POSIX_C_SOURCE 200809L
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/pixdesc.h>
#include <libswscale/swscale.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define LIMIT (128U * 1024U * 1024U)
#define FORMATS "png_pipe,jpeg_pipe,webp_pipe,wav,flac,mp3,ogg,mov,matroska,webm,avi"

static int first(const AVFormatContext *file, enum AVMediaType type) {
    for (unsigned i = 0; i < file->nb_streams; ++i) {
        const AVStream *stream = file->streams[i];
        if (stream->codecpar->codec_type == type &&
            !(stream->disposition & AV_DISPOSITION_ATTACHED_PIC))
            return (int)i;
    }
    return -1;
}

static bool metadata(const AVFormatContext *file, int video, int audio, bool print) {
    const AVCodecParameters *v = video < 0 ? NULL : file->streams[video]->codecpar;
    const AVCodecParameters *a = audio < 0 ? NULL : file->streams[audio]->codecpar;
    const char *vc = v ? avcodec_get_name(v->codec_id) : "";
    const char *ac = a ? avcodec_get_name(a->codec_id) : "";
    const char *safe = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-";
    if ((!v && !a) || (v && (v->codec_id == AV_CODEC_ID_NONE || v->width <= 0 || v->height <= 0)) ||
        (a && (a->codec_id == AV_CODEC_ID_NONE || a->sample_rate <= 0 || a->ch_layout.nb_channels <= 0)) ||
        strspn(vc, safe) != strlen(vc) || strspn(ac, safe) != strlen(ac) ||
        !strcmp(vc, "unknown") || !strcmp(ac, "unknown") ||
        !strcmp(vc, "unknown_codec") || !strcmp(ac, "unknown_codec")) return false;
    if (!print) return true;
    const char *kind = !v ? "audio" : strstr(file->iformat->name, "_pipe") ? "image" : "video";
    return printf("{\"kind\":\"%s\",\"width\":%d,\"height\":%d,\"video_codec\":\"%s\","
                  "\"audio_codec\":\"%s\",\"sample_rate\":%d,\"channels\":%d}\n",
                  kind, v ? v->width : 0, v ? v->height : 0, vc, ac,
                  a ? a->sample_rate : 0, a ? a->ch_layout.nb_channels : 0) > 0;
}

static bool emit(const unsigned char *data, size_t size) {
    return size && fwrite(data, 1, size, stdout) == size;
}

/* Linear signed 16-bit streams are already in the requested output format.
 * Buffer until the whole preview has been checked, including the last sample. */
static bool pcm(AVFormatContext *file, int stream, AVPacket *pkt) {
    const AVCodecParameters *p = file->streams[stream]->codecpar;
    if (p->codec_id != AV_CODEC_ID_PCM_S16LE || strcmp(file->iformat->name, "wav")) return true;
    if (p->ch_layout.nb_channels <= 0 || p->sample_rate <= 0) return false;
    size_t stride = 2U * (size_t)p->ch_layout.nb_channels;
    if ((size_t)p->sample_rate > LIMIT / stride) return false;
    size_t max = stride * p->sample_rate, used = 0;
    uint8_t *out = av_malloc(max);
    if (!out) return false;
    bool ok = true;
    while (used < max) {
        int status = av_read_frame(file, pkt);
        if (status == AVERROR_EOF) break;
        if (status < 0) { ok = false; break; }
        if (pkt->stream_index == stream) {
            if ((pkt->flags & AV_PKT_FLAG_CORRUPT) || pkt->size < 0 || pkt->size % stride) {
                ok = false;
                break;
            }
            size_t n = FFMIN((size_t)pkt->size, max - used);
            if (n) memcpy(out + used, pkt->data, n);
            used += n;
        }
        av_packet_unref(pkt);
    }
    ok = ok && emit(out, used);
    av_free(out);
    return ok;
}

static bool rgb(const AVFrame *frame) {
    int w = frame->width, h = frame->height;
    if (w <= 0 || h <= 0 || (unsigned)w > LIMIT / 3 / h || frame->decode_error_flags ||
        (frame->flags & AV_FRAME_FLAG_CORRUPT)) return false;
    const AVPixFmtDescriptor *fmt = av_pix_fmt_desc_get(frame->format);
    /* Leave colour-matrix, range and chroma conversion to FFmpeg's filters. */
    if (!fmt || !(fmt->flags & AV_PIX_FMT_FLAG_RGB)) return true;
    size_t size = (size_t)w * h * 3;
    if (frame->format == AV_PIX_FMT_RGB24 && frame->linesize[0] == w * 3)
        return emit(frame->data[0], size);
    uint8_t *pixels = av_malloc(size + AV_INPUT_BUFFER_PADDING_SIZE);
    if (!pixels) return false;
    uint8_t *dst[] = {pixels, NULL, NULL, NULL};
    int stride[] = {w * 3, 0, 0, 0};
    struct SwsContext *scale = sws_getContext(w, h, frame->format, w, h, AV_PIX_FMT_RGB24,
                                             SWS_BICUBIC, NULL, NULL, NULL);
    bool ok = scale && sws_scale(scale, (const uint8_t *const *)frame->data,
                                frame->linesize, 0, h, dst, stride) == h && emit(pixels, size);
    sws_freeContext(scale);
    av_free(pixels);
    return ok;
}

static bool picture(AVFormatContext *file, int stream, AVPacket *pkt) {
    const AVCodecParameters *p = file->streams[stream]->codecpar;
    if (p->width <= 0 || p->height <= 0 || (unsigned)p->width > LIMIT / 3 / p->height)
        return false;
    const AVPixFmtDescriptor *fmt = av_pix_fmt_desc_get(p->format);
    if (!fmt || !(fmt->flags & AV_PIX_FMT_FLAG_RGB)) return true;
    const AVCodec *codec = avcodec_find_decoder(p->codec_id);
    if (!codec) return false;
    AVCodecContext *decoder = avcodec_alloc_context3(codec);
    AVFrame *frame = av_frame_alloc();
    bool ok = false;
    if (!decoder || !frame || avcodec_parameters_to_context(decoder, p) < 0) goto done;
    decoder->thread_count = 1;
    decoder->err_recognition = AV_EF_EXPLODE;
    decoder->max_pixels = LIMIT / 3;
    if (avcodec_open2(decoder, codec, NULL) < 0) goto done;
    for (;;) {
        int rc = av_read_frame(file, pkt);
        bool flush = rc == AVERROR_EOF;
        if (!flush && rc < 0) break;
        if (!flush && pkt->stream_index != stream) {
            av_packet_unref(pkt);
            continue;
        }
        if (!flush && (pkt->flags & AV_PKT_FLAG_CORRUPT)) break;
        rc = avcodec_send_packet(decoder, flush ? NULL : pkt);
        av_packet_unref(pkt);
        if (rc < 0) break;
        rc = avcodec_receive_frame(decoder, frame);
        if (rc == AVERROR(EAGAIN) && !flush) continue;
        ok = rc == 0 && frame->width == p->width && frame->height == p->height && rgb(frame);
        break;
    }
done:
    av_frame_free(&frame);
    avcodec_free_context(&decoder);
    return ok;
}

int main(int argc, char **argv) {
    struct stat st;
    if (argc != 3 || argv[2][0] != '/' || stat(argv[2], &st) || !S_ISREG(st.st_mode)) return 2;
    alarm(30);
    av_log_set_level(AV_LOG_ERROR);
    AVFormatContext *file = NULL;
    AVPacket *packet = av_packet_alloc();
    AVDictionary *opts = NULL;
    bool ok = false;
    if (!packet || av_dict_set(&opts, "protocol_whitelist", "file", 0) < 0 ||
        av_dict_set(&opts, "format_whitelist", FORMATS, 0) < 0 ||
        avformat_open_input(&file, argv[2], NULL, &opts) < 0 ||
        av_dict_count(opts) || avformat_find_stream_info(file, NULL) < 0) goto done;
    int video = first(file, AVMEDIA_TYPE_VIDEO), audio = first(file, AVMEDIA_TYPE_AUDIO);
    bool info = !strcmp(argv[1], "info");
    if (!metadata(file, video, audio, info)) goto done;
    if (info) ok = true;
    if (!strcmp(argv[1], "frame") && video >= 0) ok = picture(file, video, packet);
    if (!strcmp(argv[1], "audio") && audio >= 0) ok = pcm(file, audio, packet);
done:
    av_packet_free(&packet);
    avformat_close_input(&file);
    av_dict_free(&opts);
    return ok && !fflush(stdout) ? 0 : 1;
}
