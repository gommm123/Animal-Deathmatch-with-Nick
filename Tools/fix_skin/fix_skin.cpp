// Repairs how an animal's skin follows its bones, in the .glb itself.
//
// The sculptor makes the skin in two shells, body and head, that overlap by a finger's width.
// Each shell worked out its bone weights on its own, so at the seam they disagreed: bend the neck
// and the two came apart. This joins the shells in a graph of neighbours and lets the weights
// spread over it like heat: strongly round the neck, gently at every other joint, not at all on
// the face and jaw, which have to stay crisp.
//
//   fix_skin <in.glb> <out.glb> [neck reach cm = 34] [neck passes = 260] [joint passes = 14]
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <string>
#include <unordered_map>
#include <vector>
using namespace std;
typedef vector<unsigned char> Bytes;

// ---- just enough JSON to find our way about in a file we wrote ourselves
struct J
{
	enum T { Null, Num, Str, Arr, Obj } t = Null; double n = 0; string s; vector<J> a; vector<pair<string, J>> o;
	const J& operator[](const char* k) const { for (auto& p : o) if (p.first == k) return p.second; static J none; return none; }
	const J& at(int i) const { return a[i]; }
	bool has(const char* k) const { for (auto& p : o) if (p.first == k) return true; return false; }
	int i(int d = 0) const { return t == Num ? int(n) : d; }
};
struct Parser
{
	const char* p;
	void ws() { while (*p && strchr(" \t\r\n,:", *p)) ++p; }
	J value()
	{
		ws(); J v;
		if (*p == '{') { v.t = J::Obj; ++p; for (ws(); *p != '}'; ws()) { string k = value().s; v.o.push_back({ k, value() }); } ++p; }
		else if (*p == '[') { v.t = J::Arr; ++p; for (ws(); *p != ']'; ws()) v.a.push_back(value()); ++p; }
		else if (*p == '"') { v.t = J::Str; for (++p; *p != '"'; ++p) { if (*p == '\\') ++p; v.s += *p; } ++p; }
		else if (*p == 't' || *p == 'f' || *p == 'n') { v.t = J::Num; v.n = *p == 't'; while (isalpha(*p)) ++p; }
		else { v.t = J::Num; char* e; v.n = strtod(p, &e); p = e; }
		return v;
	}
};
struct V3 { float x, y, z; };
static V3 operator-(V3 a, V3 b) { return { a.x - b.x, a.y - b.y, a.z - b.z }; }
static float dot(V3 a, V3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static float len(V3 a) { return sqrtf(dot(a, a)); }
static float smooth(float a, float b, float x) { x = min(1.f, max(0.f, (x - a) / (b - a))); return x * x * (3 - 2 * x); }

int main(int argc, char** argv)
{
	if (argc < 3) { puts("fix_skin in.glb out.glb [reach] [neck passes] [joint passes]"); return 1; }
	const float reach = (argc > 3 ? atof(argv[3]) : 34) * 0.01f;
	const int neckPasses = argc > 4 ? atoi(argv[4]) : 260, jointPasses = argc > 5 ? atoi(argv[5]) : 14;
	FILE* f = fopen(argv[1], "rb"); if (!f) { puts("cannot read"); return 1; }
	Bytes b; fseek(f, 0, SEEK_END); b.resize(ftell(f)); rewind(f); fread(b.data(), 1, b.size(), f); fclose(f);
	const uint32_t jn = *(uint32_t*)&b[12]; string text((char*)&b[20], jn); Parser ps{ text.c_str() }; J d = ps.value();
	unsigned char* bin = &b[28 + jn];
	auto at = [&](int acc, int& comp, int& count) { const J& a = d["accessors"].at(acc); const J& v = d["bufferViews"].at(a["bufferView"].i()); comp = a["componentType"].i(); count = a["count"].i(); return bin + v["byteOffset"].i() + a["byteOffset"].i(); };
	const J& prim = d["meshes"].at(0)["primitives"].at(0); const J& at_ = prim["attributes"];
	int c, n, m, cj, cw, ci;
	V3* P = (V3*)at(at_["POSITION"].i(), c, n); V3* Nr = (V3*)at(at_["NORMAL"].i(), c, m);
	unsigned char* Jt = at(at_["JOINTS_0"].i(), cj, m); float* W = (float*)at(at_["WEIGHTS_0"].i(), cw, m); unsigned char* Ix = at(prim["indices"].i(), ci, m);
	if (cw != 5126) { puts("weights are not floats"); return 1; }
	const int tris = m / 3;
	auto joint = [&](int i) { return cj == 5121 ? Jt[i] : ((uint16_t*)Jt)[i]; };
	auto index = [&](int i) { return ci == 5125 ? int(((uint32_t*)Ix)[i]) : int(((uint16_t*)Ix)[i]); };
	// Bones: names and where they are in the pose the mesh was made in.
	const J& js = d["skins"].at(0)["joints"]; const int B = int(js.a.size()); vector<string> name(B); vector<V3> joints(B);
	int ibmC, ibmN; float* ibm = (float*)at(d["skins"].at(0)["inverseBindMatrices"].i(), ibmC, ibmN);
	map<string, int> bone;
	for (int k = 0; k < B; ++k)
	{
		name[k] = d["nodes"].at(js.at(k).i())["name"].s; bone[name[k]] = k;
		const float* q = ibm + k * 16; V3 t = { q[12], q[13], q[14] }; // Rotation and shift only, so the inverse is easy.
		joints[k] = { -(q[0] * t.x + q[1] * t.y + q[2] * t.z), -(q[4] * t.x + q[5] * t.y + q[6] * t.z), -(q[8] * t.x + q[9] * t.y + q[10] * t.z) };
	}
	const V3 neck = joints[bone["neck"]], head = joints[bone["head"]], jaw = joints[bone["jaw"]];
	V3 out = jaw - head; { const float l = len(out); out = { out.x / l, out.y / l, out.z / l }; } // Roughly where the face is.

	// ---- points that sit in the same place are one point
	unordered_map<uint64_t, int> seen; vector<int> node(n); vector<V3> X, N;
	for (int i = 0; i < n; ++i)
	{
		const uint64_t key = (uint64_t(int64_t(roundf(P[i].x * 20000)) & 0x1fffff) << 42) | (uint64_t(int64_t(roundf(P[i].y * 20000)) & 0x1fffff) << 21) | uint64_t(int64_t(roundf(P[i].z * 20000)) & 0x1fffff);
		auto r = seen.insert({ key, int(X.size()) }); node[i] = r.first->second; if (r.second) { X.push_back(P[i]); N.push_back(Nr[i]); }
	}
	const int K = int(X.size());
	vector<vector<int>> near(K); map<pair<int, int>, int> edges;
	for (int t = 0; t < tris; ++t) for (int e = 0; e < 3; ++e)
	{
		int a = node[index(t * 3 + e)], q = node[index(t * 3 + (e + 1) % 3)]; if (a == q) continue; if (a > q) swap(a, q);
		if (edges[{ a, q }]++ == 0) { near[a].push_back(q); near[q].push_back(a); }
	}
	// ---- shells, and their open edges
	vector<int> shell(K, -1); int shells = 0;
	for (int i = 0; i < K; ++i) if (shell[i] < 0) { vector<int> todo{ i }; shell[i] = shells; while (!todo.empty()) { int a = todo.back(); todo.pop_back(); for (int q : near[a]) if (shell[q] < 0) { shell[q] = shells; todo.push_back(q); } } ++shells; }
	vector<char> open(K, 0); for (auto& e : edges) if (e.second == 1) open[e.first.first] = open[e.first.second] = 1;
	const float cell = 0.03f; unordered_map<uint64_t, vector<int>> grid;
	auto key = [&](int x, int y, int z) { return (uint64_t(x & 0x1fffff) << 42) | (uint64_t(y & 0x1fffff) << 21) | uint64_t(z & 0x1fffff); };
	for (int i = 0; i < K; ++i) grid[key(int(floorf(X[i].x / cell)), int(floorf(X[i].y / cell)), int(floorf(X[i].z / cell)))].push_back(i);
	int stitched = 0;
	auto extra = near;
	for (int i = 0; i < K; ++i) if (open[i])
	{
		// The nearest few points of any other shell that face the same way.
		vector<pair<float, int>> found; const int gx = int(floorf(X[i].x / cell)), gy = int(floorf(X[i].y / cell)), gz = int(floorf(X[i].z / cell));
		for (int x = -1; x <= 1; ++x) for (int y = -1; y <= 1; ++y) for (int z = -1; z <= 1; ++z) { auto g = grid.find(key(gx + x, gy + y, gz + z)); if (g != grid.end()) for (int q : g->second) if (shell[q] != shell[i] && dot(N[i], N[q]) > 0.3f) { const float l = len(X[q] - X[i]); if (l < 0.045f) found.push_back({ l, q }); } }
		if (found.empty()) continue;
		sort(found.begin(), found.end()); ++stitched;
		for (size_t k = 0; k < found.size() && k < 4; ++k) for (int w = 0; w < 3; ++w) { extra[i].push_back(found[k].second); extra[found[k].second].push_back(i); }
	}
	// ---- weights per point
	vector<float> A(size_t(K) * B, 0.f), Z; vector<int> count(K, 0);
	for (int i = 0; i < n; ++i) { ++count[node[i]]; for (int k = 0; k < 4; ++k) A[size_t(node[i]) * B + joint(i * 4 + k)] += W[i * 4 + k]; }
	for (int i = 0; i < K; ++i) for (int k = 0; k < B; ++k) A[size_t(i) * B + k] /= count[i];
	const vector<float> before = A;
	// How freely weights may spread at each point.
	vector<float> soft(K), some(K);
	const V3 run = head - neck; const float run2 = dot(run, run);
	for (int i = 0; i < K; ++i)
	{
		const float t = min(1.f, max(0.f, dot(X[i] - neck, run) / run2)); const V3 on = { neck.x + run.x * t, neck.y + run.y * t, neck.z + run.z * t };
		const float far = len(X[i] - on), face = dot(X[i] - head, out);
		const float jawShare = A[size_t(i) * B + bone["jaw"]], headShare = A[size_t(i) * B + bone["head"]];
		const float keep = (1.f - smooth(0.02f, 0.13f, face)) ; // Eyes, muzzle, teeth: hands off.
		soft[i] = (1.f - smooth(reach, reach * 1.75f, far)) * max(keep, (1.f - smooth(0.f, 0.5f, jawShare)) * (headShare < 0.5f ? 1.f : 0.f));
		some[i] = 0.6f * keep * (1.f - smooth(0.05f, 0.4f, jawShare));
	}
	auto spread = [&](const vector<float>& how, int passes)
	{
		vector<int> live; for (int i = 0; i < K; ++i) if (how[i] > 0.01f) live.push_back(i);
		Z = A;
		for (int p = 0; p < passes; ++p)
		{
			for (int i : live)
			{
				float* z = &Z[size_t(i) * B]; for (int k = 0; k < B; ++k) z[k] = 0;
				float sum = 0;
				for (int q : extra[i]) { const float w = 1.f / (0.004f + len(X[q] - X[i])); sum += w; const float* a = &A[size_t(q) * B]; for (int k = 0; k < B; ++k) z[k] += a[k] * w; }
				const float* a = &A[size_t(i) * B]; const float s = how[i];
				for (int k = 0; k < B; ++k) z[k] = sum > 0 ? a[k] + (z[k] / sum - a[k]) * s : a[k];
			}
			for (int i : live) memcpy(&A[size_t(i) * B], &Z[size_t(i) * B], B * 4);
		}
	};
	spread(some, jointPasses); spread(soft, neckPasses);
	// Crumbs: specks of skin that hang on to nothing follow whatever big piece they lie nearest to.
	vector<int> size(shells, 0); for (int i = 0; i < K; ++i) ++size[shell[i]];
	int crumbs = 0;
	for (int i = 0; i < K; ++i) if (size[shell[i]] < K / 50)
	{
		int best = -1; float l0 = 1e9f; const int gx = int(floorf(X[i].x / cell)), gy = int(floorf(X[i].y / cell)), gz = int(floorf(X[i].z / cell));
		for (int r = 1; r <= 6 && best < 0; r += 2) for (int x = -r; x <= r; ++x) for (int y = -r; y <= r; ++y) for (int z = -r; z <= r; ++z) { auto g = grid.find(key(gx + x, gy + y, gz + z)); if (g != grid.end()) for (int q : g->second) if (size[shell[q]] >= K / 50) { const float l = len(X[q] - X[i]); if (l < l0) { l0 = l; best = q; } } }
		if (best >= 0) { memcpy(&A[size_t(i) * B], &A[size_t(best) * B], B * 4); ++crumbs; }
	}
	printf("  %d crumbs\n", crumbs);
	// ---- keep the best four, write back
	auto gapOf = [&](const vector<float>& w) { double worst = 0, sum = 0; int cnt = 0; for (int i = 0; i < K; ++i) if (open[i]) for (size_t e = near[i].size(); e < extra[i].size(); e += 3) { double g = 0; for (int k = 0; k < B; ++k) g += fabs(w[size_t(i) * B + k] - w[size_t(extra[i][e]) * B + k]); worst = max(worst, g * 0.5); sum += g * 0.5; ++cnt; } printf("  the shells disagree by %.0f%% at worst, %.1f%% on average over %d stitches\n", worst * 100, cnt ? sum / cnt * 100 : 0, cnt); };
	printf("%s: %d points, %d shells, %d open, %d stitched\n", argv[1], K, shells, int(count_if(open.begin(), open.end(), [](char v) { return v != 0; })), stitched);
	gapOf(before); gapOf(A);
	for (int i = 0; i < n; ++i)
	{
		const float* a = &A[size_t(node[i]) * B]; vector<pair<float, int>> best(B); for (int k = 0; k < B; ++k) best[k] = { a[k], k };
		partial_sort(best.begin(), best.begin() + 4, best.end(), greater<pair<float, int>>()); float sum = 0; for (int k = 0; k < 4; ++k) sum += best[k].first;
		for (int k = 0; k < 4; ++k) { W[i * 4 + k] = best[k].first / sum; const int bn = best[k].first > 0 ? best[k].second : 0; if (cj == 5121) Jt[i * 4 + k] = (unsigned char)bn; else ((uint16_t*)Jt)[i * 4 + k] = (uint16_t)bn; }
	}
	// Claws and toes that were modelled below the ground come up to lie on it.
	int lifted = 0; float deepest = 0;
	for (size_t q = 0; q < d["meshes"].at(0)["primitives"].a.size(); ++q)
	{
		int pc, pn; V3* Q = (V3*)at(d["meshes"].at(0)["primitives"].at(int(q))["attributes"]["POSITION"].i(), pc, pn);
		for (int i = 0; i < pn; ++i) if (Q[i].y < 0.008f) { if (Q[i].y < 0) { ++lifted; deepest = min(deepest, Q[i].y); } Q[i].y = -0.006f + 0.014f * expf((Q[i].y - 0.008f) / 0.014f); }
	}
	printf("  %d points were under the ground, down to %.1f cm\n", lifted, -deepest * 100);
	f = fopen(argv[2], "wb"); fwrite(b.data(), 1, b.size(), f); fclose(f);
	return 0;
}
