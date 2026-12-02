using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Web.Script.Serialization;

// 只在离线 x86 进程读取旧版 SDK。Godot 无需加载原 DLL。
internal static class SpeedTreeProbe
{
    private const string Dll = "SpeedTreeRT.dll";
    private const CallingConvention Member = CallingConvention.ThisCall;
    private const int IndexedSize = 96;
    private const int LeafCardSize = 36;

    [DllImport(Dll, EntryPoint = "??0CSpeedTreeRT@@QAE@XZ", CallingConvention = Member)]
    private static extern IntPtr InitTree(IntPtr self);
    [DllImport(Dll, EntryPoint = "??1CSpeedTreeRT@@UAE@XZ", CallingConvention = Member)]
    private static extern void FreeTree(IntPtr self);
    [DllImport(Dll, EntryPoint = "??0SGeometry@CSpeedTreeRT@@QAE@XZ", CallingConvention = Member)]
    private static extern IntPtr InitGeometry(IntPtr self);
    [DllImport(Dll, EntryPoint = "??1SGeometry@CSpeedTreeRT@@QAE@XZ", CallingConvention = Member)]
    private static extern void FreeGeometry(IntPtr self);
    [DllImport(Dll, EntryPoint = "??0SMapBank@CSpeedTreeRT@@QAE@XZ", CallingConvention = Member)]
    private static extern IntPtr InitMaps(IntPtr self);
    [DllImport(Dll, EntryPoint = "??1SMapBank@CSpeedTreeRT@@QAE@XZ", CallingConvention = Member)]
    private static extern void FreeMaps(IntPtr self);
    [DllImport(Dll, EntryPoint = "?LoadTree@CSpeedTreeRT@@QAE_NPBEI@Z", CallingConvention = Member)]
    [return: MarshalAs(UnmanagedType.I1)]
    private static extern bool LoadTree(IntPtr self, byte[] data, uint length);
    [DllImport(Dll, EntryPoint = "?Compute@CSpeedTreeRT@@QAE_NPBMI_N@Z", CallingConvention = Member)]
    [return: MarshalAs(UnmanagedType.I1)]
    private static extern bool Compute(IntPtr self, IntPtr transform, uint seed, [MarshalAs(UnmanagedType.I1)] bool composite);
    [DllImport(Dll, EntryPoint = "?GetGeometry@CSpeedTreeRT@@QAEXAAUSGeometry@1@I@Z", CallingConvention = Member)]
    private static extern void Geometry(IntPtr self, IntPtr buffer, uint mask);
    [DllImport(Dll, EntryPoint = "?GetMapBank@CSpeedTreeRT@@QBEXAAUSMapBank@1@@Z", CallingConvention = Member)]
    private static extern void Maps(IntPtr self, IntPtr buffer);
    [DllImport(Dll, EntryPoint = "?GetNumCollisionObjects@CSpeedTreeRT@@QAEHXZ", CallingConvention = Member)]
    private static extern int CollisionCount(IntPtr self);
    [DllImport(Dll, EntryPoint = "?GetCollisionObject@CSpeedTreeRT@@QAEXIAAW4ECollisionObjectType@1@PAM11@Z", CallingConvention = Member)]
    private static extern void Collision(IntPtr self, uint index, out int kind, [Out] float[] position, [Out] float[] dimensions, [Out] float[] euler);
    [DllImport(Dll, EntryPoint = "?GetCurrentError@CSpeedTreeRT@@SAPBDXZ", CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr Error();
    [DllImport(Dll, EntryPoint = "?SetTextureFlip@CSpeedTreeRT@@SAX_N@Z", CallingConvention = CallingConvention.Cdecl)]
    private static extern void SetTextureFlip([MarshalAs(UnmanagedType.I1)] bool flip);

    private static IntPtr At(IntPtr pointer, int offset)
    {
        return Marshal.ReadIntPtr(pointer, offset);
    }

    private static int Count(IntPtr pointer, int offset, int limit)
    {
        int count = Marshal.ReadInt32(pointer, offset);
        if (count < 0 || count > limit)
            throw new InvalidDataException("SpeedTree SDK 计数超出预期，检查头文件和 DLL 是否配套");
        return count;
    }

    private static float[] Floats(IntPtr pointer, int offset, int count)
    {
        var data = new float[count];
        if (count > 0)
            Marshal.Copy(IntPtr.Add(pointer, offset * 4), data, 0, count);
        return data;
    }

    private static int[] Indices(IntPtr pointer, int count)
    {
        var data = new int[count];
        if (count > 0)
            Marshal.Copy(pointer, data, 0, count);
        return data;
    }

    private static string Texture(IntPtr maps, int offset)
    {
        IntPtr layer = At(maps, offset);
        return layer == IntPtr.Zero ? "" : Marshal.PtrToStringAnsi(At(layer, 0)) ?? "";
    }

    // 偏移对应配套 speedtreert.h 的 x86 SGeometry::SIndexed。
    private static object IndexedGeometry(IntPtr indexed)
    {
        int vertices = Count(indexed, 16, 100000);
        if (vertices == 0 || Count(indexed, 0, 64) == 0)
            return null;
        int strips = Count(At(indexed, 4), 0, 20000);
        IntPtr lengths = At(At(indexed, 8), 0);
        IntPtr stripPointers = At(At(indexed, 12), 0);
        var triangles = new List<int>();
        for (int strip = 0; strip < strips; strip++)
        {
            int[] indexes = Indices(At(stripPointers, strip * 4), Count(lengths, strip * 4, 500000));
            for (int i = 2; i < indexes.Length; i++)
            {
                int a = indexes[i - 2], b = indexes[i - 1], c = indexes[i];
                if (a < 0 || b < 0 || c < 0 || a >= vertices || b >= vertices || c >= vertices)
                    throw new InvalidDataException("SpeedTree 三角带索引越界");
                if (a == b || a == c || b == c)
                    continue;
                triangles.Add((i & 1) == 0 ? a : b);
                triangles.Add((i & 1) == 0 ? b : a);
                triangles.Add(c);
            }
        }
        return new { points = Floats(At(indexed, 36), 0, vertices * 3),
            uv = Floats(At(indexed, 64), 0, vertices * 2), indices = triangles };
    }

    // 叶片保留原中心、局部网格和纹理坐标，以便离线预览检查。
    private static object Leaves(IntPtr geometry)
    {
        var leaves = new List<object>();
        if (Count(geometry, 2 * IndexedSize, 64) == 0)
            return leaves;
        IntPtr lod = At(geometry, 2 * IndexedSize + 4);
        int count = Count(lod, 8, 50000);
        IntPtr cards = At(lod, 68);
        for (int i = 0; i < count; i++)
        {
            int type = Marshal.ReadByte(At(lod, 24), i);
            IntPtr card = IntPtr.Add(cards, type * LeafCardSize);
            IntPtr mesh = At(card, 32);
            object meshData = null;
            if (mesh != IntPtr.Zero)
            {
                int vertices = Count(mesh, 0, 10000);
                meshData = new { points = Floats(At(mesh, 4), 0, vertices * 3),
                    uv = Floats(At(mesh, 8), 0, vertices * 2),
                    indices = Indices(At(mesh, 28), Count(mesh, 24, 100000)) };
            }
            leaves.Add(new { center = Floats(At(lod, 28), i * 3, 3),
                normal = Floats(At(lod, 40), i * 12, 3),
                binormal = Floats(At(lod, 44), i * 12, 3),
                tangent = Floats(At(lod, 48), i * 12, 3),
                size = Floats(card, 0, 2), pivot = Floats(card, 2, 2),
                angles = Floats(card, 4, 2), uv = Floats(At(card, 24), 0, 8), mesh = meshData });
        }
        return leaves;
    }

    public static int Main(string[] args)
    {
        if (IntPtr.Size != 4 || args.Length != 2)
        {
            Console.Error.WriteLine("用法：x86 SpeedTreeProbe.exe <输入.spt> <输出.json>");
            return 2;
        }
        // SDK 对象的私有布局由其构造函数初始化。缓冲区只在本进程使用。
        IntPtr tree = Marshal.AllocHGlobal(4096);
        IntPtr geometry = Marshal.AllocHGlobal(4096);
        IntPtr maps = Marshal.AllocHGlobal(4096);
        bool treeReady = false, geometryReady = false, mapsReady = false;
        try
        {
            byte[] data = File.ReadAllBytes(args[0]);
            InitTree(tree);
            treeReady = true;
            SetTextureFlip(true);
            // 原 RTreeSceneNode 使用默认种子 1。
            if (!LoadTree(tree, data, (uint)data.Length) || !Compute(tree, IntPtr.Zero, 1, true))
                throw new InvalidDataException(Marshal.PtrToStringAnsi(Error()));
            InitGeometry(geometry);
            geometryReady = true;
            InitMaps(maps);
            mapsReady = true;
            Geometry(tree, geometry, 7);
            Maps(tree, maps);
            var collisions = new List<object>();
            for (uint index = 0; index < CollisionCount(tree); index++)
            {
                var position = new float[3];
                var dimensions = new float[3];
                var euler = new float[3];
                int kind;
                Collision(tree, index, out kind, position, dimensions, euler);
                collisions.Add(new { kind, position, dimensions, euler });
            }
            var result = new { branch_texture = Texture(maps, 0), composite_texture = Texture(maps, 20),
                branches = IndexedGeometry(geometry), fronds = IndexedGeometry(IntPtr.Add(geometry, IndexedSize)),
                leaves = Leaves(geometry), collisions };
            var serializer = new JavaScriptSerializer { MaxJsonLength = Int32.MaxValue };
            File.WriteAllText(args[1], serializer.Serialize(result));
            Console.WriteLine("SpeedTree 源几何已导出");
            return 0;
        }
        catch (Exception error)
        {
            Console.Error.WriteLine(error);
            return 1;
        }
        finally
        {
            if (mapsReady) FreeMaps(maps);
            if (geometryReady) FreeGeometry(geometry);
            if (treeReady) FreeTree(tree);
            Marshal.FreeHGlobal(maps);
            Marshal.FreeHGlobal(geometry);
            Marshal.FreeHGlobal(tree);
        }
    }
}
