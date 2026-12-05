/// The one shader: a triangle that covers the drawable, and 4:4:4 BT.709 video-range YCbCr to RGB.
enum PictureShader {
  static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Corner {
      float4 position [[position]];
      float2 at;
    };

    vertex Corner picture_vertex(uint id [[vertex_id]]) {
      float2 at = float2((id << 1) & 2, id & 2);
      Corner corner;
      corner.position = float4(at * float2(2, -2) + float2(-1, 1), 0, 1);
      corner.at = at;
      return corner;
    }

    fragment float4 picture_fragment(
      Corner in [[stage_in]],
      texture2d<float> luma [[texture(0)]],
      texture2d<float> chroma [[texture(1)]],
      sampler pick [[sampler(0)]]
    ) {
      float y = (luma.sample(pick, in.at).r - 16.0 / 255.0) * (255.0 / 219.0);
      float2 c = (chroma.sample(pick, in.at).rg - 128.0 / 255.0) * (255.0 / 224.0);
      return float4(y + 1.5748 * c.y, y - 0.1873 * c.x - 0.4681 * c.y, y + 1.8556 * c.x, 1);
    }
    """
}
