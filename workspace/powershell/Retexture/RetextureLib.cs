// Shared geometry / WAD helpers for the Cold Ice retexture tooling
// (Find-RetexturePairs.ps1, Retexture-Map.ps1). Loaded with Add-Type.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

namespace Retex
{
    public static class V3
    {
        public static double[] Sub(double[] a, double[] b) { return new[] { a[0] - b[0], a[1] - b[1], a[2] - b[2] }; }
        public static double[] Add(double[] a, double[] b) { return new[] { a[0] + b[0], a[1] + b[1], a[2] + b[2] }; }
        public static double[] Mul(double[] a, double s) { return new[] { a[0] * s, a[1] * s, a[2] * s }; }
        public static double Dot(double[] a, double[] b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
        public static double[] Cross(double[] a, double[] b) { return new[] { a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0] }; }
        public static double Len(double[] a) { return Math.Sqrt(Dot(a, a)); }
    }

    public class Face
    {
        public int Line;            // 0-based line index in the .map
        public string Tex;          // as written
        public string TexLower;
        public double[] P0, P1, P2, N;
        public double D;
        public double[] U, V;
        public double UOff, VOff, Rot, SU, SV;
        public List<double[]> Poly;
        public double Area;
        public double[] Center;
        public Brush Brush;
        public string Surface = "";  // floor | wall | ceiling
        public bool SkyAbove;        // vertical ray from the face hits sky or the void
        public double SkyFraction = -1;  // upward faces only, with ClassifySky(threshold): share of sampled points open to the sky
        public string AboveTex = "";
    }

    public class Brush
    {
        public List<Face> Faces = new List<Face>();
        public Entity Ent;
        public int Line;
        public double[] Min, Max;
        public bool Blocking;
    }

    public class Entity
    {
        public List<KeyValuePair<string, string>> KV = new List<KeyValuePair<string, string>>();
        public List<Brush> Brushes = new List<Brush>();
        public int Line;
        public string Get(string k)
        {
            foreach (var kv in KV) if (kv.Key == k) return kv.Value;
            return null;
        }
        public string Class { get { return Get("classname") ?? ""; } }
        public double[] Origin
        {
            get
            {
                var o = Get("origin"); if (o == null) return null;
                var p = o.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
                if (p.Length != 3) return null;
                return new[] { MapFile.Num(p[0]), MapFile.Num(p[1]), MapFile.Num(p[2]) };
            }
        }
    }

    public class MapFile
    {
        public string Path;
        public string[] Lines;
        public List<Entity> Ents = new List<Entity>();
        public List<Brush> Brushes = new List<Brush>();
        public List<Face> Faces = new List<Face>();

        public static readonly Regex FaceRx = new Regex(
            @"^(\s*\(\s*(\S+)\s+(\S+)\s+(\S+)\s*\)\s*\(\s*(\S+)\s+(\S+)\s+(\S+)\s*\)\s*\(\s*(\S+)\s+(\S+)\s+(\S+)\s*\)\s*)(\S+)(\s*\[\s*(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s*\]\s*\[\s*(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s*\]\s*(\S+)\s+(\S+)\s+(\S+).*)$",
            RegexOptions.Compiled);
        static readonly Regex KvRx = new Regex("^\\s*\"([^\"]*)\"\\s+\"([^\"]*)\"\\s*$", RegexOptions.Compiled);

        public static double Num(string s) { double v; return double.TryParse(s, NumberStyles.Float, CultureInfo.InvariantCulture, out v) && !double.IsNaN(v) ? v : 0; }  // tolerates editor junk like -1.#IND

        public static readonly HashSet<string> ToolTex = new HashSet<string> {
            "null", "clip", "origin", "aaatrigger", "hint", "skip", "bevel", "clipbevel", "solidhint", "boundingbox", "cliphull1", "cliphull2", "cliphull3" };
        static readonly HashSet<string> NonBlocking = new HashSet<string> {
            "func_ladder", "func_illusionary", "func_water", "func_buyzone", "func_bomb_target", "func_hostage_rescue", "func_friction", "func_mortar_field", "env_bubbles" };

        public static MapFile Load(string path)
        {
            var m = new MapFile { Path = path, Lines = File.ReadAllLines(path) };
            int depth = 0; Entity ent = null; Brush br = null;
            for (int i = 0; i < m.Lines.Length; i++)
            {
                var t = m.Lines[i].Trim();
                if (t == "{")
                {
                    depth++;
                    if (depth == 1) { ent = new Entity { Line = i }; m.Ents.Add(ent); }
                    else if (depth == 2) { br = new Brush { Ent = ent, Line = i }; ent.Brushes.Add(br); m.Brushes.Add(br); }
                    continue;
                }
                if (t == "}") { if (depth == 2) br = null; depth--; continue; }
                if (depth == 1)
                {
                    var kv = KvRx.Match(m.Lines[i]);
                    if (kv.Success) ent.KV.Add(new KeyValuePair<string, string>(kv.Groups[1].Value, kv.Groups[2].Value));
                }
                else if (depth == 2 && br != null)
                {
                    var g = FaceRx.Match(m.Lines[i]);
                    if (!g.Success) continue;
                    var gr = g.Groups;
                    var f = new Face
                    {
                        Line = i, Brush = br, Tex = gr[11].Value, TexLower = gr[11].Value.ToLowerInvariant(),
                        P0 = new[] { Num(gr[2].Value), Num(gr[3].Value), Num(gr[4].Value) },
                        P1 = new[] { Num(gr[5].Value), Num(gr[6].Value), Num(gr[7].Value) },
                        P2 = new[] { Num(gr[8].Value), Num(gr[9].Value), Num(gr[10].Value) },
                        U = new[] { Num(gr[13].Value), Num(gr[14].Value), Num(gr[15].Value) }, UOff = Num(gr[16].Value),
                        V = new[] { Num(gr[17].Value), Num(gr[18].Value), Num(gr[19].Value) }, VOff = Num(gr[20].Value),
                        Rot = Num(gr[21].Value), SU = Num(gr[22].Value), SV = Num(gr[23].Value)
                    };
                    br.Faces.Add(f); m.Faces.Add(f);
                }
            }
            m.BuildGeometry();
            return m;
        }

        void BuildGeometry()
        {
            foreach (var f in Faces)
            {
                // hlcsg PlaneFromPoints: normal = (p0 - p1) x (p2 - p1), points outward
                var n = V3.Cross(V3.Sub(f.P0, f.P1), V3.Sub(f.P2, f.P1));
                double l = V3.Len(n);
                if (l < 1e-9) { f.N = null; continue; }
                f.N = V3.Mul(n, 1.0 / l);
                f.D = V3.Dot(f.N, f.P1);
                f.Surface = f.N[2] > 0.7 ? "floor" : (f.N[2] < -0.7 ? "ceiling" : "wall");
            }
            foreach (var b in Brushes)
            {
                var mn = new[] { double.MaxValue, double.MaxValue, double.MaxValue };
                var mx = new[] { double.MinValue, double.MinValue, double.MinValue };
                foreach (var f in b.Faces)
                {
                    if (f.N == null) continue;
                    var w = BaseWinding(f.N, f.D);
                    foreach (var o in b.Faces)
                    {
                        if (o == f || o.N == null) continue;
                        w = ClipBack(w, o.N, o.D);
                        if (w.Count < 3) break;
                    }
                    if (w.Count < 3) continue;
                    f.Poly = w; f.Area = PolyArea(w);
                    var c = new double[3];
                    foreach (var p in w) { c = V3.Add(c, p); for (int k = 0; k < 3; k++) { mn[k] = Math.Min(mn[k], p[k]); mx[k] = Math.Max(mx[k], p[k]); } }
                    f.Center = V3.Mul(c, 1.0 / w.Count);
                }
                b.Min = mn; b.Max = mx;
                bool allTool = b.Faces.All(f => ToolTex.Contains(f.TexLower));
                string cls = b.Ent.Class;
                b.Blocking = !allTool && !cls.StartsWith("trigger_") && !NonBlocking.Contains(cls) && mn[0] <= mx[0];
            }
        }

        public static List<double[]> BaseWinding(double[] n, double d)
        {
            int axis = 0; double best = -1;
            for (int k = 0; k < 3; k++) if (Math.Abs(n[k]) > best) { best = Math.Abs(n[k]); axis = k; }
            double[] up = axis == 2 ? new double[] { 1, 0, 0 } : new double[] { 0, 0, 1 };
            up = V3.Sub(up, V3.Mul(n, V3.Dot(up, n)));
            up = V3.Mul(up, 1.0 / V3.Len(up));
            var right = V3.Cross(up, n);
            const double S = 131072;
            up = V3.Mul(up, S); right = V3.Mul(right, S);
            var org = V3.Mul(n, d);
            return new List<double[]> {
                V3.Add(V3.Sub(org, right), up), V3.Add(V3.Add(org, right), up),
                V3.Sub(V3.Add(org, right), up), V3.Sub(V3.Sub(org, right), up) };
        }

        // keep the part of the winding behind the plane (inside the brush)
        public static List<double[]> ClipBack(List<double[]> w, double[] n, double d)
        {
            const double eps = 0.01;
            var o = new List<double[]>();
            for (int i = 0; i < w.Count; i++)
            {
                var a = w[i]; var b = w[(i + 1) % w.Count];
                double da = V3.Dot(n, a) - d, db = V3.Dot(n, b) - d;
                if (da <= eps) o.Add(a);
                if ((da > eps && db < -eps) || (da < -eps && db > eps))
                {
                    double t = da / (da - db);
                    o.Add(V3.Add(a, V3.Mul(V3.Sub(b, a), t)));
                }
            }
            return o;
        }

        public static double PolyArea(List<double[]> w)
        {
            var s = new double[3];
            for (int i = 1; i + 1 < w.Count; i++) s = V3.Add(s, V3.Cross(V3.Sub(w[i], w[0]), V3.Sub(w[i + 1], w[0])));
            return V3.Len(s) / 2;
        }

        // Cast a vertical ray from every face; SkyAbove = first blocking brush hit is sky, or nothing is hit.
        // floorFraction > 0: an upward face (floor or slope, normal z >= 0.3) whose centre ray is blocked still counts
        // as outdoors when at least that share of its visible area (SkyFraction) is open to the sky, so partly
        // overhung ground is not left out.
        public void ClassifySky() { ClassifySky(0); }

        public void ClassifySky(double floorFraction)
        {
            ClassifyCentres();
            if (floorFraction <= 0) return;
            foreach (var f in Faces)
            {
                if (f.Poly == null || f.SkyAbove || f.N[2] < 0.3 || ToolTex.Contains(f.TexLower) || f.TexLower == "sky") continue;
                f.SkyFraction = SkyFractionOf(f, 16);
                if (f.SkyFraction >= floorFraction) f.SkyAbove = true;
            }
        }

        // Share of points (every `step` units across a floor) whose vertical ray reaches sky or the void.
        // Points buried in another brush (the face continues under a wall or step) are not visible and don't count.
        public double SkyFractionOf(Face f, double step)
        {
            double x0 = f.Poly.Min(q => q[0]), x1 = f.Poly.Max(q => q[0]), y0 = f.Poly.Min(q => q[1]), y1 = f.Poly.Max(q => q[1]);
            int n = 0, open = 0;
            for (double x = x0 + step / 2; x < x1; x += step)
                for (double y = y0 + step / 2; y < y1; y += step)
                {
                    if (!InPoly2D(f.Poly, x, y)) continue;
                    double z = (f.D - f.N[0] * x - f.N[1] * y) / f.N[2];
                    var o = new[] { x, y, z + 1 };
                    if (PointSolid(o)) continue;
                    double t; var hit = CastRay(o, new[] { 0.0, 0, 1 }, 1e6, out t);
                    if (hit != null && hit.TexLower != "sky" && t < 2) continue;
                    n++; if (hit == null || hit.TexLower == "sky") open++;
                }
            return n == 0 ? (f.SkyAbove ? 1 : 0) : (double)open / n;
        }

        static bool InPoly2D(List<double[]> poly, double x, double y)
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

        void ClassifyCentres()
        {
            var blocking = Brushes.Where(b => b.Blocking).ToList();
            var dir = new double[] { 0, 0, 1 };
            foreach (var f in Faces)
            {
                if (f.Poly == null) continue;
                var o = V3.Add(V3.Add(f.Center, V3.Mul(f.N, 1.0)), new double[] { 0, 0, 1.0 });
                double bestT = double.MaxValue; Face hit = null;
                foreach (var b in blocking)
                {
                    if (o[0] < b.Min[0] - 0.01 || o[0] > b.Max[0] + 0.01 || o[1] < b.Min[1] - 0.01 || o[1] > b.Max[1] + 0.01 || b.Max[2] < o[2]) continue;
                    double tmin = double.MinValue, tmax = double.MaxValue; Face enter = null; bool miss = false;
                    foreach (var p in b.Faces)
                    {
                        if (p.N == null) continue;
                        double den = V3.Dot(p.N, dir), dist = V3.Dot(p.N, o) - p.D;
                        if (Math.Abs(den) < 1e-9) { if (dist > 0.01) { miss = true; break; } continue; }
                        double t = -dist / den;
                        if (den < 0) { if (t > tmin) { tmin = t; enter = p; } }
                        else if (t < tmax) tmax = t;
                    }
                    if (miss || tmin > tmax || tmin < 0 || enter == null) continue;
                    if (tmin < bestT) { bestT = tmin; hit = enter; }
                }
                f.AboveTex = hit == null ? "" : hit.TexLower;
                f.SkyAbove = hit == null || hit.TexLower == "sky";
            }
        }

        public string Region(Face f) { return f.Surface + (f.SkyAbove ? "-out" : "-in"); }

        List<Brush> _blocking;
        List<Brush> BlockingBrushes { get { return _blocking ?? (_blocking = Brushes.Where(b => b.Blocking).ToList()); } }

        // First blocking face hit by a ray (dir need not be normalised); null = nothing within maxT.
        public Face CastRay(double[] o, double[] dir, double maxT, out double hitT)
        {
            hitT = double.MaxValue; Face hit = null;
            foreach (var b in BlockingBrushes)
            {
                // slab test against the brush bounds first
                double t0 = 0, t1 = maxT; bool skip = false;
                for (int k = 0; k < 3 && !skip; k++)
                {
                    if (Math.Abs(dir[k]) < 1e-12) { if (o[k] < b.Min[k] - 0.01 || o[k] > b.Max[k] + 0.01) skip = true; continue; }
                    double a = (b.Min[k] - 0.01 - o[k]) / dir[k], c = (b.Max[k] + 0.01 - o[k]) / dir[k];
                    if (a > c) { var tmp = a; a = c; c = tmp; }
                    t0 = Math.Max(t0, a); t1 = Math.Min(t1, c); if (t0 > t1) skip = true;
                }
                if (skip) continue;
                double tmin = double.MinValue, tmax = double.MaxValue; Face enter = null; bool miss = false;
                foreach (var p in b.Faces)
                {
                    if (p.N == null) continue;
                    double den = V3.Dot(p.N, dir), dist = V3.Dot(p.N, o) - p.D;
                    if (Math.Abs(den) < 1e-12) { if (dist > 0.01) { miss = true; break; } continue; }
                    double t = -dist / den;
                    if (den < 0) { if (t > tmin) { tmin = t; enter = p; } }
                    else if (t < tmax) tmax = t;
                }
                if (miss || tmin > tmax || tmin < 0 || enter == null || tmin > maxT) continue;
                if (tmin < hitT) { hitT = tmin; hit = enter; }
            }
            return hit;
        }

        public bool PointSolid(double[] p)
        {
            foreach (var b in BlockingBrushes)
            {
                if (p[0] < b.Min[0] || p[0] > b.Max[0] || p[1] < b.Min[1] || p[1] > b.Max[1] || p[2] < b.Min[2] || p[2] > b.Max[2]) continue;
                bool inside = true;
                foreach (var f in b.Faces) { if (f.N != null && V3.Dot(f.N, p) - f.D > 0.01) { inside = false; break; } }
                if (inside) return true;
            }
            return false;
        }

        // Outdoor overhang edges for icicles: a horizontal underside face (ceiling) of a solid brush meets a
        // vertical face of the same brush whose top is open to the sky. Returns the clear runs along each edge
        // (nothing solid in the strip volume, open air below, open air in front).
        public List<LedgeEdge> FindLedgeEdges(double minLen, double stripHeight, double depth)
        {
            var res = new List<LedgeEdge>();
            foreach (var b in BlockingBrushes)
            {
                string cls = b.Ent.Class;
                if (cls != "worldspawn" && cls != "func_detail" && cls != "func_wall") continue;
                foreach (var c in b.Faces)
                {
                    if (c.Poly == null || c.N[2] > -0.99) continue;
                    double zc = c.Poly.Average(p => p[2]);
                    foreach (var w in b.Faces)
                    {
                        if (w.Poly == null || Math.Abs(w.N[2]) > 0.02 || !w.SkyAbove || ToolTex.Contains(w.TexLower) || w.TexLower == "sky") continue;
                        // edge of the underside polygon lying on the wall plane
                        for (int i = 0; i < c.Poly.Count; i++)
                        {
                            var a = c.Poly[i]; var e = c.Poly[(i + 1) % c.Poly.Count];
                            if (Math.Abs(V3.Dot(w.N, a) - w.D) > 0.1 || Math.Abs(V3.Dot(w.N, e) - w.D) > 0.1) continue;
                            var dirv = V3.Sub(e, a); double len = V3.Len(dirv); if (len < minLen) continue;
                            var u = V3.Mul(dirv, 1.0 / len);
                            var nh = V3.Mul(new[] { w.N[0], w.N[1], 0.0 }, 1.0 / Math.Sqrt(w.N[0] * w.N[0] + w.N[1] * w.N[1]));
                            // sample every 8 units; a sample is clear when the strip volume, the air below it and the air in front are empty
                            int n = (int)Math.Floor(len / 8);
                            var clear = new bool[n + 1];
                            for (int s = 0; s <= n; s++)
                            {
                                var p = V3.Add(a, V3.Mul(u, Math.Min(len, s * 8.0)));
                                var inStrip = V3.Add(p, V3.Mul(nh, -depth / 2)); inStrip[2] = zc - stripHeight / 2;
                                var below = V3.Add(p, V3.Mul(nh, -depth / 2)); below[2] = zc - stripHeight - 24;
                                var front = V3.Add(p, V3.Mul(nh, 12)); front[2] = zc - stripHeight / 2;
                                clear[s] = !PointSolid(inStrip) && !PointSolid(below) && !PointSolid(front);
                            }
                            int start = -1;
                            for (int s = 0; s <= n + 1; s++)
                            {
                                bool ok = s <= n && clear[s];
                                if (ok && start < 0) start = s;
                                if (!ok && start >= 0)
                                {
                                    double s0 = start * 8.0 + 2, s1 = Math.Min(len, (s - 1) * 8.0) - 2;
                                    if (s1 - s0 >= minLen)
                                    {
                                        var p0 = V3.Add(a, V3.Mul(u, s0)); var p1 = V3.Add(a, V3.Mul(u, s1)); p0[2] = zc; p1[2] = zc;
                                        var mid = V3.Mul(V3.Add(p0, p1), 0.5);
                                        double tDown; var probe = V3.Add(mid, V3.Mul(nh, -depth / 2)); probe[2] = zc - stripHeight - 1;
                                        var floor = CastRay(probe, new double[] { 0, 0, -1 }, 4096, out tDown);
                                        res.Add(new LedgeEdge { P0 = p0, P1 = p1, Z = zc, N = nh, Length = s1 - s0, Under = c, Wall = w, Brush = b,
                                            Drop = (floor == null || floor.TexLower == "sky") ? 4096 : tDown + stripHeight + 1, FloorTex = floor == null ? "" : floor.TexLower });  // over the void / skybox = not a ledge players stand under
                                    }
                                    start = -1;
                                }
                            }
                        }
                    }
                }
            }
            return res;
        }

        // Roofed floor faces whose texture matches `rx` (e.g. snow) while the surrounding floor (other brushes
        // within `radius` horizontally and `dz` vertically) is mostly something else: a snow patch inside a
        // paved room. Snow under a bridge or porch, surrounded by more snow, is not reported.
        public List<Face> FloorIslands(Regex rx, double radius, double dz)
        {
            var floors = Faces.Where(f => f.Poly != null && f.Surface == "floor" && !ToolTex.Contains(f.TexLower) && f.TexLower != "sky").ToList();
            var res = new List<Face>();
            foreach (var f in floors)
            {
                if (f.SkyAbove || !rx.IsMatch(f.TexLower)) continue;
                double same = 0, other = 0;
                foreach (var o in floors)
                {
                    if (o.Brush == f.Brush) continue;
                    double dx = o.Center[0] - f.Center[0], dy = o.Center[1] - f.Center[1];
                    if (dx * dx + dy * dy > radius * radius || Math.Abs(o.Center[2] - f.Center[2]) > dz) continue;
                    if (rx.IsMatch(o.TexLower)) same += o.Area; else other += o.Area;
                }
                if (other > 0 && other > same) res.Add(f);
            }
            return res;
        }
    }

    // Player spawn helpers: the standing hull is 32x32x72 with the origin 36 above its feet.
    public class SpawnSpace
    {
        public MapFile Map;
        public List<Brush> Solid = new List<Brush>();       // what a player collides with (incl. CLIP)
        public List<Brush> Avoid = new List<Brush>();       // trigger_hurt / trigger_push / func_water volumes
        static readonly HashSet<string> Passable = new HashSet<string> {
            "func_illusionary", "func_ladder", "func_water", "func_buyzone", "func_bomb_target", "func_hostage_rescue", "func_friction", "env_bubbles", "func_mortar_field" };
        static readonly HashSet<string> NoCollide = new HashSet<string> { "origin", "aaatrigger", "hint", "skip", "bevel", "solidhint" };
        public const double HX = 16, HY = 16, HZ = 36;

        public SpawnSpace(MapFile m)
        {
            Map = m;
            foreach (var b in m.Brushes)
            {
                string cls = b.Ent.Class;
                if (b.Min[0] > b.Max[0]) continue;
                if (cls == "trigger_hurt" || cls == "trigger_push" || cls == "func_water" || cls == "trigger_teleport") { Avoid.Add(b); continue; }
                if (cls.StartsWith("trigger_") || Passable.Contains(cls)) continue;
                if (b.Faces.All(f => NoCollide.Contains(f.TexLower))) continue;
                Solid.Add(b);
            }
        }

        static bool Inside(Brush b, double[] p, double ex, double ey, double ez)
        {
            if (p[0] + ex < b.Min[0] || p[0] - ex > b.Max[0] || p[1] + ey < b.Min[1] || p[1] - ey > b.Max[1] || p[2] + ez < b.Min[2] || p[2] - ez > b.Max[2]) return false;
            foreach (var f in b.Faces)
            {
                if (f.N == null) continue;
                double support = ex * Math.Abs(f.N[0]) + ey * Math.Abs(f.N[1]) + ez * Math.Abs(f.N[2]);
                if (V3.Dot(f.N, p) - f.D - support > -0.5) return false;   // separated by this plane (0.5 unit slack)
            }
            return true;
        }

        // true when a standing player at `origin` overlaps solid geometry
        public bool HullBlocked(double[] origin) { foreach (var b in Solid) if (Inside(b, origin, HX, HY, HZ)) return true; return false; }
        public string AvoidAt(double[] origin, double margin)
        {
            foreach (var b in Avoid) if (Inside(b, origin, HX + margin, HY + margin, HZ)) return b.Ent.Class + (b.Ent.Get("dmg") != null ? " dmg " + b.Ent.Get("dmg") : "");
            return null;
        }

        // distance from `origin` down to the first solid floor under the hull centre (MaxValue = none)
        public double FloorBelow(double[] origin, out Face floor)
        {
            floor = null; double best = double.MaxValue;
            foreach (var b in Solid)
            {
                if (origin[0] < b.Min[0] || origin[0] > b.Max[0] || origin[1] < b.Min[1] || origin[1] > b.Max[1] || b.Min[2] > origin[2]) continue;
                double tmin = double.MinValue, tmax = double.MaxValue; Face enter = null; bool miss = false;
                foreach (var f in b.Faces)
                {
                    if (f.N == null) continue;
                    double den = -f.N[2], dist = V3.Dot(f.N, origin) - f.D;
                    if (Math.Abs(den) < 1e-12) { if (dist > 0.01) { miss = true; break; } continue; }
                    double t = -dist / den;
                    if (den < 0) { if (t > tmin) { tmin = t; enter = f; } } else if (t < tmax) tmax = t;
                }
                if (miss || tmin > tmax || tmin < 0 || enter == null) continue;
                if (tmin < best) { best = tmin; floor = enter; }
            }
            return best;
        }

        // free distance along a horizontal direction at eye height (origin + 28), for a 2-unit probe
        public double OpenDistance(double[] origin, double yawDeg, double maxDist)
        {
            double r = yawDeg * Math.PI / 180;
            var eye = new[] { origin[0], origin[1], origin[2] + 28 };
            var dir = new[] { Math.Cos(r), Math.Sin(r), 0.0 };
            double best = maxDist;
            foreach (var b in Solid)
            {
                double tmin = double.MinValue, tmax = double.MaxValue; bool miss = false; bool any = false;
                foreach (var f in b.Faces)
                {
                    if (f.N == null) continue;
                    double den = V3.Dot(f.N, dir), dist = V3.Dot(f.N, eye) - f.D;
                    if (Math.Abs(den) < 1e-12) { if (dist > 0.01) { miss = true; break; } continue; }
                    double t = -dist / den; any = true;
                    if (den < 0) { if (t > tmin) tmin = t; } else if (t < tmax) tmax = t;
                }
                if (miss || !any || tmin > tmax || tmax < 0) continue;
                double hit = Math.Max(0, tmin);
                if (hit < best) best = hit;
            }
            return best;
        }

        // Walkable flood fill over floor samples (x, y, floorZ): a sample is a node when a standing hull fits
        // there and it is outside hurt/push/water volumes; neighbours are one grid step apart (8-connected),
        // up to 18 units higher (stairs) or any amount lower (dropping off a ledge), with the hull clear at
        // the midpoint. Seeds are the samples nearest to each seed point (items, weapons, spawns).
        public bool[] Reachable(List<double[]> samples, List<double[]> seeds, double step)
        {
            int n = samples.Count;
            var ok = new bool[n]; var grid = new Dictionary<long, List<int>>();
            Func<double, double, long> key = (x, y) => ((long)Math.Round(x / step) + 100000) * 1000003L + ((long)Math.Round(y / step) + 100000);
            for (int i = 0; i < n; i++)
            {
                var o = new[] { samples[i][0], samples[i][1], samples[i][2] + 40 };
                ok[i] = !HullBlocked(o) && AvoidAt(o, 0) == null;
                if (!ok[i]) continue;
                long k = key(samples[i][0], samples[i][1]); List<int> l; if (!grid.TryGetValue(k, out l)) grid[k] = l = new List<int>(); l.Add(i);
            }
            var seen = new bool[n]; var q = new Queue<int>();
            foreach (var sd in seeds)
            {
                int best = -1; double bd = double.MaxValue;
                for (int i = 0; i < n; i++)
                {
                    if (!ok[i]) continue;
                    double dx = samples[i][0] - sd[0], dy = samples[i][1] - sd[1], dz = samples[i][2] + 40 - sd[2];
                    if (Math.Abs(dz) > 48) continue;
                    double d = dx * dx + dy * dy; if (d < bd && d <= 96 * 96) { bd = d; best = i; }
                }
                if (best >= 0 && !seen[best]) { seen[best] = true; q.Enqueue(best); }
            }
            while (q.Count > 0)
            {
                int i = q.Dequeue(); var a = samples[i];
                for (int dx = -1; dx <= 1; dx++) for (int dy = -1; dy <= 1; dy++)
                {
                    if (dx == 0 && dy == 0) continue;
                    List<int> l; if (!grid.TryGetValue(key(a[0] + dx * step, a[1] + dy * step), out l)) continue;
                    foreach (int j in l)
                    {
                        if (seen[j]) continue;
                        var b = samples[j]; double dz = b[2] - a[2];
                        if (dz > 18) continue;
                        var mid = new[] { (a[0] + b[0]) / 2, (a[1] + b[1]) / 2, Math.Max(a[2], b[2]) + 40 };
                        if (HullBlocked(mid)) continue;
                        seen[j] = true; q.Enqueue(j);
                    }
                }
            }
            return seen;
        }

        // floor sample points (x, y, floor z) on walkable upward faces of solid brushes, every `step` units
        public List<double[]> FloorSamples(double step)
        {
            var res = new List<double[]>();
            foreach (var b in Solid)
            {
                foreach (var f in b.Faces)
                {
                    if (f.Poly == null || f.N[2] < 0.7 || MapFile.ToolTex.Contains(f.TexLower) || f.TexLower == "sky") continue;
                    double x0 = f.Poly.Min(q => q[0]), x1 = f.Poly.Max(q => q[0]), y0 = f.Poly.Min(q => q[1]), y1 = f.Poly.Max(q => q[1]);
                    for (double x = Math.Ceiling(x0 / step) * step; x <= x1; x += step)
                        for (double y = Math.Ceiling(y0 / step) * step; y <= y1; y += step)
                        {
                            if (!InPoly2D(f.Poly, x, y)) continue;
                            double z = (f.D - f.N[0] * x - f.N[1] * y) / f.N[2];
                            res.Add(new[] { x, y, z });
                        }
                }
            }
            return res;
        }

        static bool InPoly2D(List<double[]> poly, double x, double y)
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
    }

    public class LedgeEdge
    {
        public double[] P0, P1, N;   // run endpoints at the underside height, outward horizontal normal of the wall
        public double Z, Length, Drop; // Drop: distance from the underside down to the first solid surface
        public string FloorTex;
        public Face Under, Wall;
        public Brush Brush;
    }

    public class FacePair
    {
        public Face F, O;        // final face, best original face
        public double Frac;      // overlap area / final face area
    }

    public static class Matcher
    {
        static long Key(int a, int b, int c) { return ((long)(a + 1000) * 2001 + (b + 1000)) * 2001 + (c + 1000); }

        // project to 2D by dropping the dominant normal axis
        static List<double[]> Proj(List<double[]> w, int drop, double[] shift)
        {
            var r = new List<double[]>();
            foreach (var p in w)
            {
                var q = shift == null ? p : V3.Add(p, shift);
                r.Add(drop == 0 ? new[] { q[1], q[2] } : drop == 1 ? new[] { q[0], q[2] } : new[] { q[0], q[1] });
            }
            double s = 0; for (int i = 0; i < r.Count; i++) { var a = r[i]; var b = r[(i + 1) % r.Count]; s += a[0] * b[1] - b[0] * a[1]; }
            if (s < 0) r.Reverse();
            return r;
        }

        static double Area2(List<double[]> r)
        {
            double s = 0; for (int i = 0; i < r.Count; i++) { var a = r[i]; var b = r[(i + 1) % r.Count]; s += a[0] * b[1] - b[0] * a[1]; }
            return Math.Abs(s) / 2;
        }

        static double Overlap2D(List<double[]> subj, List<double[]> clip)
        {
            var o = subj;
            for (int i = 0; i < clip.Count && o.Count >= 3; i++)
            {
                var a = clip[i]; var b = clip[(i + 1) % clip.Count];
                var inp = o; o = new List<double[]>();
                for (int j = 0; j < inp.Count; j++)
                {
                    var p = inp[j]; var q = inp[(j + 1) % inp.Count];
                    double sp = (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]);
                    double sq = (b[0] - a[0]) * (q[1] - a[1]) - (b[1] - a[1]) * (q[0] - a[0]);
                    if (sp >= -1e-6) o.Add(p);
                    if ((sp >= -1e-6) != (sq >= -1e-6))
                    {
                        double t = sp / (sp - sq);
                        o.Add(new[] { p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t });
                    }
                }
            }
            return o.Count >= 3 ? Area2(o) : 0;
        }

        // Pair every final face with the original face sharing its plane (within dTol, after shifting the
        // original by `offset`) that overlaps it most. Faces that were split or merged still pair by area.
        public static List<FacePair> Match(MapFile orig, MapFile fin, double[] offset, double dTol)
        {
            var idx = new Dictionary<long, List<Face>>();
            foreach (var f in orig.Faces)
            {
                if (f.Poly == null) continue;
                long k = Key((int)Math.Round(f.N[0] * 100), (int)Math.Round(f.N[1] * 100), (int)Math.Round(f.N[2] * 100));
                List<Face> l; if (!idx.TryGetValue(k, out l)) idx[k] = l = new List<Face>(); l.Add(f);
            }
            var res = new List<FacePair>();
            foreach (var f in fin.Faces)
            {
                if (f.Poly == null || f.Area < 1) continue;
                int a = (int)Math.Round(f.N[0] * 100), b = (int)Math.Round(f.N[1] * 100), c = (int)Math.Round(f.N[2] * 100);
                int drop = 0; for (int k = 1; k < 3; k++) if (Math.Abs(f.N[k]) > Math.Abs(f.N[drop])) drop = k;
                List<double[]> fp = null;
                Face best = null; double bestA = 0;
                for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++)
                {
                    List<Face> l; if (!idx.TryGetValue(Key(a + x, b + y, c + z), out l)) continue;
                    foreach (var o in l)
                    {
                        if (V3.Dot(o.N, f.N) < 0.9995) continue;
                        if (Math.Abs(o.D + V3.Dot(o.N, offset) - f.D) > dTol) continue;
                        if (fp == null) fp = Proj(f.Poly, drop, null);
                        double ov = Overlap2D(fp, Proj(o.Poly, drop, offset));
                        if (ov > bestA) { bestA = ov; best = o; }
                    }
                }
                if (best != null && bestA > 0.5) res.Add(new FacePair { F = f, O = best, Frac = Math.Min(1, bestA / f.Area) });
            }
            return res;
        }

        // Per-axis map shift (orig -> final), voted from the distances of axis-aligned planes. A non-zero
        // shift is only used when it clearly beats zero, so maps that were merely edited stay at 0.
        public static double[] DetectOffset(MapFile orig, MapFile fin)
        {
            var res = new double[3];
            for (int ax = 0; ax < 3; ax++)
            {
                var od = new HashSet<long>(); var fd = new HashSet<long>();
                foreach (var f in orig.Faces) if (f.N != null && Math.Abs(f.N[ax]) > 0.999) od.Add((long)Math.Round(f.D * Math.Sign(f.N[ax])));
                foreach (var f in fin.Faces) if (f.N != null && Math.Abs(f.N[ax]) > 0.999) fd.Add((long)Math.Round(f.D * Math.Sign(f.N[ax])));
                var votes = new Dictionary<long, int>();
                foreach (var a in fd) foreach (var b in od) { long k = a - b; if (Math.Abs(k) > 8192) continue; int v; votes.TryGetValue(k, out v); votes[k] = v + 1; }
                if (votes.Count == 0) continue;
                var top = votes.OrderByDescending(kv => kv.Value).First();
                int zero; votes.TryGetValue(0, out zero);
                if (top.Key != 0 && top.Value > zero * 1.5 && top.Value >= 20) res[ax] = top.Key;
            }
            return res;
        }
        public static bool SameAlignment(Face a, Face b)
        {
            return V3.Dot(a.U, b.U) > 0.999 && V3.Dot(a.V, b.V) > 0.999 && Math.Abs(a.UOff - b.UOff) < 0.01 && Math.Abs(a.VOff - b.VOff) < 0.01
                && Math.Abs(a.SU - b.SU) < 0.001 && Math.Abs(a.SV - b.SV) < 0.001;
        }
    }

    public class TexInfo
    {
        public string Name, Wad; public int W, H;
        public double Hot;     // share of saturated yellow/orange pixels (hue 20-65 deg)
        public double Red, Blue, White, Lum;
        public List<string> AlsoIn = new List<string>();
    }

    public static class Wads
    {
        // first-wins, in the order Compile-Map.psm1 writes wads.cfg
        public static readonly string[] CompileOrder = { "coldice", "datafloe", "thetemple", "glacialcore", "latenightxmas", "storm", "brr_dm", "decals", "halflife", "icerink", "liquids", "spacepirate", "spraypaint", "xeno" };

        public static Dictionary<string, TexInfo> Load(string dir, bool colors) { return Load(dir, colors, new string[0]); }

        // `extra` WADs (an add-on's own, e.g. "cryotamination") load after the base list, as in Compile-Map's -NoWad list
        public static Dictionary<string, TexInfo> Load(string dir, bool colors, string[] extra)
        {
            var res = new Dictionary<string, TexInfo>();
            foreach (var w in CompileOrder.Concat(extra))
            {
                var p = System.IO.Path.Combine(dir, w + ".wad");
                if (!File.Exists(p)) continue;
                var data = File.ReadAllBytes(p);
                int n = BitConverter.ToInt32(data, 4), off = BitConverter.ToInt32(data, 8);
                for (int i = 0; i < n; i++)
                {
                    int e = off + i * 32, fp = BitConverter.ToInt32(data, e);
                    string name = Encoding.ASCII.GetString(data, e + 16, 16).Split('\0')[0].ToLowerInvariant();
                    TexInfo ex;
                    if (res.TryGetValue(name, out ex)) { ex.AlsoIn.Add(w); continue; }
                    var t = new TexInfo { Name = name, Wad = w };
                    if (data[e + 12] == 0x43)
                    {
                        t.W = BitConverter.ToInt32(data, fp + 16); t.H = BitConverter.ToInt32(data, fp + 20);
                        if (colors && t.W > 0 && t.H > 0 && t.W <= 1024 && t.H <= 1024) Colorize(t, data, fp);
                    }
                    res[name] = t;
                }
            }
            return res;
        }

        static void Colorize(TexInfo t, byte[] data, int fp)
        {
            int w = t.W, h = t.H, o0 = BitConverter.ToInt32(data, fp + 24);
            int pal = fp + 40 + w * h + (w / 2) * (h / 2) + (w / 4) * (h / 4) + (w / 8) * (h / 8) + 2;
            if (pal + 768 > data.Length) return;
            bool masked = t.Name.StartsWith("{");
            int n = 0, hot = 0, red = 0, blue = 0, white = 0; double lum = 0;
            for (int i = 0; i < w * h; i += 2)
            {
                int c = data[fp + o0 + i];
                if (masked && c == 255) continue;
                double r = data[pal + c * 3] / 255.0, g = data[pal + c * 3 + 1] / 255.0, b = data[pal + c * 3 + 2] / 255.0;
                double mx = Math.Max(r, Math.Max(g, b)), mn = Math.Min(r, Math.Min(g, b)), s = mx > 0 ? (mx - mn) / mx : 0, hue = 0;
                if (mx - mn > 1e-6)
                {
                    if (mx == r) hue = 60 * (((g - b) / (mx - mn)) % 6);
                    else if (mx == g) hue = 60 * ((b - r) / (mx - mn) + 2);
                    else hue = 60 * ((r - g) / (mx - mn) + 4);
                    if (hue < 0) hue += 360;
                }
                n++; lum += 0.299 * r + 0.587 * g + 0.114 * b;
                if (s > 0.45 && mx > 0.35 && hue >= 20 && hue <= 65) hot++;
                if (s > 0.45 && mx > 0.3 && (hue < 15 || hue > 345)) red++;
                if (s > 0.3 && mx > 0.25 && hue >= 180 && hue <= 260) blue++;
                if (s < 0.15 && mx > 0.7) white++;
            }
            if (n == 0) return;
            t.Hot = (double)hot / n; t.Red = (double)red / n; t.Blue = (double)blue / n; t.White = (double)white / n; t.Lum = lum / n;
        }
    }
}
