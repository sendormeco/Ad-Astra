import com.android.apksig.ApkVerifier;
import com.android.apksig.apk.ApkUtils;
import java.io.*;
import java.nio.ByteBuffer;
import java.security.MessageDigest;
import java.security.cert.X509Certificate;
import java.util.*;
import java.util.zip.*;

/** Validate APK identity before signing and verify the resulting APK with AOSP apksig. */
public final class ReleaseCheck {
    static byte[] manifest(File file) throws Exception {
        try (ZipFile zip = new ZipFile(file)) {
            ZipEntry entry = zip.getEntry("AndroidManifest.xml");
            if (entry == null || entry.getSize() < 1 || entry.getSize() > 4194304)
                throw new IOException("Missing or invalid AndroidManifest.xml");
            try (InputStream input = zip.getInputStream(entry)) {
                return input.readNBytes(4194304);
            }
        }
    }

    static long checkRelease(byte[] xml) throws Exception {
        String name = ApkUtils.getPackageNameFromBinaryAndroidManifest(ByteBuffer.wrap(xml));
        long code = ApkUtils.getLongVersionCodeFromBinaryAndroidManifest(ByteBuffer.wrap(xml));
        if (!"com.example.adastra".equals(name) ||
                ApkUtils.getDebuggableFromBinaryAndroidManifest(ByteBuffer.wrap(xml)))
            throw new IOException("Wrong APK package or debug build: " + name);
        System.out.println(name + " versionCode=" + code);
        return code;
    }

    static Set<String> signers(File file) throws Exception {
        ApkVerifier.Result result = new ApkVerifier.Builder(file).build().verify();
        if (!result.isVerified())
            throw new IOException("APK signature verification failed: " + result.getErrors());
        Set<String> digests = new TreeSet<>();
        for (X509Certificate cert : result.getSignerCertificates()) {
            byte[] fingerprint = MessageDigest.getInstance("SHA-256").digest(cert.getEncoded());
            StringBuilder sb = new StringBuilder();
            for (byte b : fingerprint) sb.append(String.format(Locale.ROOT, "%02X", b & 255));
            digests.add(sb.toString());
        }
        if (digests.isEmpty()) throw new IOException("Missing APK signing certificate");
        System.out.println(file.getName() + " SHA-256 certificate " + digests);
        return digests;
    }

    public static void main(String[] args) throws Exception {
        if (args.length < 1 || args.length > 3) throw new IllegalArgumentException("Expected input [signed [previous]]");
        byte[] source = manifest(new File(args[0]));
        long code = checkRelease(source);
        if (code != 10) throw new IOException("Expected Ad Astra 1.12 with versionCode 10");
        if (args.length == 1) return;
        File signed = new File(args[1]);
        if (!Arrays.equals(manifest(signed), source)) throw new IOException("AndroidManifest.xml changed");
        Set<String> actual = signers(signed);
        if (args.length == 3) {
            File previous = new File(args[2]);
            long oldCode = checkRelease(manifest(previous));
            if (oldCode >= code) throw new IOException("Previous versionCode is too high");
            if (!signers(previous).equals(actual)) throw new IOException("Signing certificate mismatch");
            System.out.println("Update certificate and version verified.");
        }
    }
}
