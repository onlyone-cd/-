import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

// 通过随包工具读取索引和文件内容。只提取调用者点名的条目。
public class ExtractRaiderz {
    public static void main(String[] args) throws IOException {
        if (args.length < 3) {
            throw new IllegalArgumentException("用法：ExtractRaiderz 客户端根目录 输出目录 归档内部路径...");
        }
        Path client = Path.of(args[0]).toRealPath();
        Path output = Path.of(args[1]).toRealPath();
        if (output.startsWith(client)) {
            throw new IllegalArgumentException("请使用客户端根目录之外的输出目录");
        }
        MsfFile index = MsfFile.read(client.toString());
        if (index == null) {
            throw new IOException("客户端索引读取失败");
        }
        Map<String, List<MsfEntry>> byName = new HashMap<>();
        Map<String, MsfEntry> byVolumeAndName = new HashMap<>();
        for (var volume : index.fileindex.values()) {
            for (MsfEntry entry : volume.values()) {
                byName.computeIfAbsent(normalize(entry.fileName), key -> new ArrayList<>()).add(entry);
                byVolumeAndName.put(normalize(entry.mrfFileName + "/" + entry.fileName), entry);
            }
        }
        if (args[2].equals("--catalog-list") && args.length == 4) {
            for (String key : Files.readAllLines(Path.of(args[3]))) {
                MsfEntry entry = byVolumeAndName.get(normalize(key));
                try {
                    if (entry == null) {
                        throw new IOException("归档内没有该条目");
                    }
                    extract(client, output, entry, entry.mrfFileName + "/" + entry.fileName);
                } catch (Exception error) {
                    System.err.printf("%s\t%s%n", key, error.getMessage());
                }
            }
            return;
        }
        for (int i = 2; i < args.length; i++) {
            String key = normalize(args[i]);
            List<MsfEntry> matches = byName.getOrDefault(key, List.of());
            if (matches.size() != 1) {
                throw new IOException("预期唯一条目，实际有 " + matches.size() + " 条：" + args[i]);
            }
            MsfEntry entry = matches.getFirst();
            extract(client, output, entry, entry.fileName);
            System.out.printf("%s | %s | %d bytes%n", entry.mrfFileName, entry.fileName, entry.size);
        }
    }

    private static void extract(Path client, Path output, MsfEntry entry, String name) throws IOException {
        Path relative = Path.of(name.replace('\\', '/')).normalize();
        if (relative.isAbsolute() || relative.startsWith("..")) {
            throw new IOException("索引内路径异常：" + name);
        }
        Path target = output.resolve(relative);
        Files.createDirectories(target.getParent());
        if (!target.getParent().toRealPath().startsWith(output) || Files.isSymbolicLink(target)) {
            throw new IOException("输出路径不能离开隔离目录：" + target);
        }
        byte[] content = entry.getFileData(client.toString());
        if (content == null || content.length != entry.size) {
            throw new IOException("解包后的长度与索引不符：" + entry.fileName);
        }
        Files.write(target, content);
    }

    private static String normalize(String value) {
        return value.replace('\\', '/').toLowerCase(Locale.ROOT);
    }
}

