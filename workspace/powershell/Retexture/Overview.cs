using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;

namespace Retex
{
    public class OverviewInfo { public double Zoom, OriginX, OriginY, OriginZ, Height; public int Faces; public double[] Bounds; }

    public static class Overview
    {
        class Tex { public int W, H; public byte[] Px; public byte[] Pal; }
        static Dictionary<string, Tex> texes = new Dictionary<string, Tex>();

        static void IndexWads(string dir, string[] extra)
        {
            foreach (var w in Wads.CompileOrder.Concat(extra))
            {
                var p = Path.Combine(dir, w + ".wad"); if (!File.Exists(p)) continue;
                var d = File.ReadAllBytes(p); int n = BitConverter.ToInt32(d, 4), off = BitConverter.ToInt32(d, 8);
                for (int i = 0; i < n; i++)
                {
                    int e = off + i * 32; if (d[e + 12] != 0x43) continue;
                    string nm = Encoding.ASCII.GetString(d, e + 16, 16).Split('\0')[0].ToLowerInvariant();
                    if (texes.ContainsKey(nm)) continue;
                    int fp = BitConverter.ToInt32(d, e), tw = BitConverter.ToInt32(d, fp + 16), th = BitConverter.ToInt32(d, fp + 20), o = BitConverter.ToInt32(d, fp + 24);
                    int pal = fp + 40 + tw * th + (tw / 2) * (th / 2) + (tw / 4) * (th / 4) + (tw / 8) * (th / 8) + 2;
                    if (tw <= 0 || th <= 0 || pal + 768 > d.Length) continue;
                    var t = new Tex { W = tw, H = th, Px = new byte[tw * th], Pal = new byte[768] };
                    Buffer.BlockCopy(d, fp + o, t.Px, 0, tw * th); Buffer.BlockCopy(d, pal, t.Pal, 0, 768);
                    texes[nm] = t;
                }
            }
        }

        // Renders the playable floors top-down as the spectator overview draws them with ROTATED 1:
        // pixel (px,py) -> world x = ox + (px-512)*8/zoom, y = oy + (384-py)*8/zoom (hud_spectator.cpp).
        public static OverviewInfo Render(string mapPath, string wadsDir, string bmpOut, double step, string[] extraWads)
        {
            IndexWads(wadsDir, extraWads);
            var m = MapFile.Load(mapPath);
            var sp = new SpawnSpace(m);
            var samples = new List<double[]>(); var owner = new List<Face>();
            foreach (var b in sp.Solid)
                foreach (var f in b.Faces)
                {
                    if (f.Poly == null || f.N[2] < 0.7 || MapFile.ToolTex.Contains(f.TexLower) || f.TexLower == "sky") continue;
                    double x0 = f.Poly.Min(q => q[0]), x1 = f.Poly.Max(q => q[0]), y0 = f.Poly.Min(q => q[1]), y1 = f.Poly.Max(q => q[1]);
                    var pts = new List<double[]> { new[] { f.Center[0], f.Center[1] } };
                    for (double x = Math.Ceiling(x0 / step) * step; x <= x1; x += step)
                        for (double y = Math.Ceiling(y0 / step) * step; y <= y1; y += step)
                            if (InPoly(f.Poly, x, y)) pts.Add(new[] { x, y });
                    foreach (var p in pts) { samples.Add(new[] { p[0], p[1], (f.D - f.N[0] * p[0] - f.N[1] * p[1]) / f.N[2] }); owner.Add(f); }
                }
            var seeds = m.Ents.Where(e => e.Origin != null && (e.Class == "info_player_deathmatch" || e.Class.StartsWith("weapon_") || e.Class.StartsWith("ammo_") || e.Class.StartsWith("item_"))).Select(e => e.Origin).ToList();
            var reach = sp.Reachable(samples, seeds, step);
            var faces = new HashSet<Face>();
            for (int i = 0; i < samples.Count; i++) if (reach[i]) faces.Add(owner[i]);
            var draw = faces.ToList();
            foreach (var b in m.Brushes)
                if (b.Ent.Class == "func_water") foreach (var f in b.Faces) if (f.Poly != null && f.N[2] > 0.7) draw.Add(f);

            double minX = double.MaxValue, maxX = double.MinValue, minY = double.MaxValue, maxY = double.MinValue, minZ = double.MaxValue, maxZ = double.MinValue;
            foreach (var f in faces) foreach (var q in f.Poly)
            { minX = Math.Min(minX, q[0]); maxX = Math.Max(maxX, q[0]); minY = Math.Min(minY, q[1]); maxY = Math.Max(maxY, q[1]); minZ = Math.Min(minZ, q[2]); maxZ = Math.Max(maxZ, q[2]); }
            double zoom = Math.Floor(Math.Min(8192 / ((maxX - minX) * 1.06), 6144 / ((maxY - minY) * 1.06)) * 100) / 100;
            double ox = Math.Round((minX + maxX) / 2, 2), oy = Math.Round((minY + maxY) / 2, 2);
            const int W = 1024, H = 768; double upp = 8 / zoom;

            var zb = new double[W * H]; var col = new int[W * H];
            for (int i = 0; i < zb.Length; i++) zb[i] = double.NegativeInfinity;
            foreach (var f in draw)
            {
                Tex t; texes.TryGetValue(f.TexLower, out t);
                bool water = f.Brush.Ent.Class == "func_water";
                double x0 = f.Poly.Min(q => q[0]), x1 = f.Poly.Max(q => q[0]), y0 = f.Poly.Min(q => q[1]), y1 = f.Poly.Max(q => q[1]);
                int px0 = Math.Max(0, (int)Math.Floor((x0 - ox) / upp + 512)), px1 = Math.Min(W - 1, (int)Math.Ceiling((x1 - ox) / upp + 512));
                int py0 = Math.Max(0, (int)Math.Floor(384 - (y1 - oy) / upp)), py1 = Math.Min(H - 1, (int)Math.Ceiling(384 - (y0 - oy) / upp));
                for (int py = py0; py <= py1; py++)
                    for (int px = px0; px <= px1; px++)
                    {
                        double x = ox + (px + 0.5 - 512) * upp, y = oy + (384 - py - 0.5) * upp;
                        if (!InPoly(f.Poly, x, y)) continue;
                        double z = (f.D - f.N[0] * x - f.N[1] * y) / f.N[2];
                        if (water) z += 0.01;
                        int k = py * W + px; if (z <= zb[k]) continue;
                        zb[k] = z;
                        int r = 128, g = 128, bl = 128;
                        if (t != null)
                        {
                            double su = f.SU == 0 ? 1 : f.SU, sv = f.SV == 0 ? 1 : f.SV;
                            double s = (x * f.U[0] + y * f.U[1] + z * f.U[2]) / su + f.UOff, tt = (x * f.V[0] + y * f.V[1] + z * f.V[2]) / sv + f.VOff;
                            int ix = (int)Math.Floor(s) % t.W; if (ix < 0) ix += t.W;
                            int iy = (int)Math.Floor(tt) % t.H; if (iy < 0) iy += t.H;
                            int c = t.Px[iy * t.W + ix];
                            if (f.TexLower.StartsWith("{") && c == 255) { zb[k] = double.NegativeInfinity; continue; }
                            r = t.Pal[c * 3]; g = t.Pal[c * 3 + 1]; bl = t.Pal[c * 3 + 2];
                        }
                        double sh = 0.75 + 0.45 * (maxZ > minZ ? (z - minZ) / (maxZ - minZ) : 0.5);
                        col[k] = (Clamp(r * sh) << 16) | (Clamp(g * sh) << 8) | Clamp(bl * sh);
                    }
            }
            // darken the lower side of ledges and outline the walls against the background
            var outc = new int[W * H];
            for (int py = 0; py < H; py++)
                for (int px = 0; px < W; px++)
                {
                    int k = py * W + px;
                    if (double.IsNegativeInfinity(zb[k]))
                    {
                        bool near = false;
                        for (int dy = -2; dy <= 2 && !near; dy++) for (int dx = -2; dx <= 2; dx++)
                        { int qx = px + dx, qy = py + dy; if (qx >= 0 && qy >= 0 && qx < W && qy < H && !double.IsNegativeInfinity(zb[qy * W + qx])) { near = true; break; } }
                        outc[k] = near ? 0x1c1e26 : 0x00ff00; continue;
                    }
                    double hi = zb[k];
                    for (int dy = -2; dy <= 2; dy++) for (int dx = -2; dx <= 2; dx++)
                    { int qx = px + dx, qy = py + dy; if (qx >= 0 && qy >= 0 && qx < W && qy < H) hi = Math.Max(hi, zb[qy * W + qx]); }
                    int cc = col[k];
                    if (hi - zb[k] > 24) cc = ((((cc >> 16) & 255) * 55 / 100) << 16) | ((((cc >> 8) & 255) * 55 / 100) << 8) | ((cc & 255) * 55 / 100);
                    outc[k] = cc;
                }
            WriteBmp8(outc, W, H, bmpOut);
            return new OverviewInfo { Zoom = zoom, OriginX = ox, OriginY = oy, OriginZ = Math.Round((minZ + maxZ) / 2, 2), Height = Math.Floor(minZ - 32), Faces = faces.Count, Bounds = new[] { minX, maxX, minY, maxY, minZ, maxZ } };
        }

        static int Clamp(double v) { return v < 0 ? 0 : v > 255 ? 255 : (int)v; }

        static bool InPoly(List<double[]> poly, double x, double y)
        {
            int pos = 0, neg = 0;
            for (int i = 0; i < poly.Count; i++)
            {
                var a = poly[i]; var b = poly[(i + 1) % poly.Count];
                double c = (b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0]);
                if (c > 1e-6) pos++; else if (c < -1e-6) neg++;
            }
            return pos == 0 || neg == 0;
        }

        // popularity palette on 5-bit-per-channel colours; pure green kept exact for the background
        static void WriteBmp8(int[] px, int w, int h, string path)
        {
            var hist = new Dictionary<int, int>();
            foreach (var c in px) { if (c == 0x00ff00) continue; int k = Q(c); int n; hist.TryGetValue(k, out n); hist[k] = n + 1; }
            var pal = new List<int> { 0x00ff00 };
            var sums = new Dictionary<int, long[]>();
            foreach (var c in px) { if (c == 0x00ff00) continue; int k = Q(c); long[] s; if (!sums.TryGetValue(k, out s)) sums[k] = s = new long[4]; s[0] += (c >> 16) & 255; s[1] += (c >> 8) & 255; s[2] += c & 255; s[3]++; }
            foreach (var kv in hist.OrderByDescending(kv => kv.Value).Take(255))
            { var s = sums[kv.Key]; pal.Add((int)(s[0] / s[3]) << 16 | (int)(s[1] / s[3]) << 8 | (int)(s[2] / s[3])); }
            while (pal.Count < 256) pal.Add(0);
            var cache = new Dictionary<int, byte>();
            var data = new byte[w * h];
            for (int y = 0; y < h; y++)
                for (int x = 0; x < w; x++)
                {
                    int c = px[y * w + x]; byte idx;
                    if (c == 0x00ff00) idx = 0;
                    else if (!cache.TryGetValue(Q(c), out idx))
                    {
                        int best = 1; long bd = long.MaxValue;
                        for (int i = 1; i < 256; i++)
                        {
                            int p = pal[i]; long dr = ((p >> 16) & 255) - ((c >> 16) & 255), dg = ((p >> 8) & 255) - ((c >> 8) & 255), db = (p & 255) - (c & 255);
                            long d = 3 * dr * dr + 4 * dg * dg + 2 * db * db; if (d < bd) { bd = d; best = i; }
                        }
                        idx = (byte)best; cache[Q(c)] = idx;
                    }
                    data[(h - 1 - y) * w + x] = idx;
                }
            using (var fs = new BinaryWriter(File.Create(path)))
            {
                int off = 14 + 40 + 1024;
                fs.Write((byte)'B'); fs.Write((byte)'M'); fs.Write(off + data.Length); fs.Write(0); fs.Write(off);
                fs.Write(40); fs.Write(w); fs.Write(h); fs.Write((short)1); fs.Write((short)8); fs.Write(0); fs.Write(data.Length); fs.Write(2835); fs.Write(2835); fs.Write(256); fs.Write(256);
                foreach (var p in pal) { fs.Write((byte)(p & 255)); fs.Write((byte)((p >> 8) & 255)); fs.Write((byte)((p >> 16) & 255)); fs.Write((byte)0); }
                fs.Write(data);
            }
        }
        static int Q(int c) { return (((c >> 19) & 31) << 10) | (((c >> 11) & 31) << 5) | ((c >> 3) & 31); }
    }
}
