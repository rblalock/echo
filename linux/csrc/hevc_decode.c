#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <libavcodec/avcodec.h>
#include <libavutil/frame.h>
#include <libavutil/imgutils.h>
#include <libavutil/log.h>
#include <libavutil/pixfmt.h>

typedef struct EchoHevcDecoder {
    AVCodecContext *ctx;
    AVPacket *pkt;
    AVFrame *frame;
} EchoHevcDecoder;

typedef struct EchoDecodedPlane {
    const uint8_t *data;
    int32_t linesize;
} EchoDecodedPlane;

typedef struct EchoDecodedFrame {
    int32_t width;
    int32_t height;
    int32_t pix_fmt; // 0 = YUV444P, 1 = YUV420P, 2 = YUV422P, -1 = unsupported
    int32_t color_range; // 0 = limited/video, 1 = full
    EchoDecodedPlane planes[3];
} EchoDecodedFrame;

EchoHevcDecoder *echo_hevc_create(int32_t thread_count) {
    av_log_set_level(AV_LOG_ERROR);

    const AVCodec *codec = avcodec_find_decoder(AV_CODEC_ID_HEVC);
    if (!codec) {
        return NULL;
    }

    EchoHevcDecoder *dec = calloc(1, sizeof(EchoHevcDecoder));
    if (!dec) {
        return NULL;
    }

    dec->ctx = avcodec_alloc_context3(codec);
    dec->pkt = av_packet_alloc();
    dec->frame = av_frame_alloc();
    if (!dec->ctx || !dec->pkt || !dec->frame) {
        if (dec->frame) av_frame_free(&dec->frame);
        if (dec->pkt) av_packet_free(&dec->pkt);
        if (dec->ctx) avcodec_free_context(&dec->ctx);
        free(dec);
        return NULL;
    }

    // Zero-frame-delay low-latency decode: slice threading only (never frame threading,
    // which buffers N frames in flight and adds unacceptable interactive latency).
    dec->ctx->flags |= AV_CODEC_FLAG_LOW_DELAY;
    dec->ctx->flags2 |= AV_CODEC_FLAG2_FAST;
    dec->ctx->thread_type = FF_THREAD_SLICE;
    dec->ctx->thread_count = thread_count > 0 ? thread_count : 4;

    if (avcodec_open2(dec->ctx, codec, NULL) < 0) {
        av_frame_free(&dec->frame);
        av_packet_free(&dec->pkt);
        avcodec_free_context(&dec->ctx);
        free(dec);
        return NULL;
    }

    return dec;
}

void echo_hevc_destroy(EchoHevcDecoder *dec) {
    if (!dec) return;
    if (dec->frame) av_frame_free(&dec->frame);
    if (dec->pkt) av_packet_free(&dec->pkt);
    if (dec->ctx) avcodec_free_context(&dec->ctx);
    free(dec);
}

void echo_hevc_flush(EchoHevcDecoder *dec) {
    if (!dec || !dec->ctx) return;
    avcodec_flush_buffers(dec->ctx);
}

// Decodes a single Annex-B access unit.
// Returns:
//   1 if a frame was produced (fields written to `out`; pointers valid until next decode/flush/destroy)
//   0 if no frame yet (EAGAIN)
//  <0 on error
int32_t echo_hevc_decode(
    EchoHevcDecoder *dec,
    const uint8_t *annexb_data,
    int32_t annexb_len,
    EchoDecodedFrame *out
) {
    if (!dec || !annexb_data || annexb_len <= 0 || !out) {
        return -1;
    }

    av_packet_unref(dec->pkt);
    if (av_new_packet(dec->pkt, annexb_len) < 0) {
        return -2;
    }
    memcpy(dec->pkt->data, annexb_data, (size_t)annexb_len);

    int ret = avcodec_send_packet(dec->ctx, dec->pkt);
    av_packet_unref(dec->pkt);
    if (ret < 0) {
        return ret;
    }

    av_frame_unref(dec->frame);
    ret = avcodec_receive_frame(dec->ctx, dec->frame);
    if (ret == AVERROR(EAGAIN)) {
        return 0;
    }
    if (ret < 0) {
        return ret;
    }

    out->width = dec->frame->width;
    out->height = dec->frame->height;
    out->color_range = (dec->frame->color_range == AVCOL_RANGE_JPEG) ? 1 : 0;

    switch (dec->frame->format) {
        case AV_PIX_FMT_YUV444P:
        case AV_PIX_FMT_YUVJ444P:
            out->pix_fmt = 0;
            if (dec->frame->format == AV_PIX_FMT_YUVJ444P) {
                out->color_range = 1;
            }
            break;
        case AV_PIX_FMT_YUV420P:
        case AV_PIX_FMT_YUVJ420P:
            out->pix_fmt = 1;
            if (dec->frame->format == AV_PIX_FMT_YUVJ420P) {
                out->color_range = 1;
            }
            break;
        case AV_PIX_FMT_YUV422P:
        case AV_PIX_FMT_YUVJ422P:
            out->pix_fmt = 2;
            if (dec->frame->format == AV_PIX_FMT_YUVJ422P) {
                out->color_range = 1;
            }
            break;
        default:
            out->pix_fmt = -1;
            return -100;
    }

    for (int i = 0; i < 3; i++) {
        out->planes[i].data = dec->frame->data[i];
        out->planes[i].linesize = dec->frame->linesize[i];
    }

    return 1;
}
