package net.kdt.patchjna;

import java.io.*;
import java.lang.instrument.ClassFileTransformer;
import java.lang.instrument.IllegalClassFormatException;
import java.lang.instrument.Instrumentation;
import java.lang.reflect.InvocationTargetException;
import java.security.ProtectionDomain;

public class PatchJNAAgent implements ClassFileTransformer {
    public byte[] transform(ClassLoader loader, String className, Class<?> classBeingRedefined,
    ProtectionDomain protectionDomain, byte[] classfileBuffer) throws IllegalClassFormatException {
        // null means "unchanged". Returning the buffer makes the JVM treat every
        // class as rewritten. The name itself is null for some generated classes.
        if (!"com/sun/jna/Platform".equals(className)) return null;

        System.out.println("PatchJNAAgent: Replacing class");
        try (InputStream inputStream = PatchJNAAgent.class.getClassLoader().getResourceAsStream("com/sun/jna/Platform.class.patch")) {
            ByteArrayOutputStream patched = new ByteArrayOutputStream();
            byte[] buffer = new byte[8192];
            for (int n; (n = inputStream.read(buffer)) != -1;) {
                patched.write(buffer, 0, n);
            }
            return patched.toByteArray();
        } catch (Exception e) {
            e.printStackTrace();
            return null;
        }
    }

    public static void premain(String args, Instrumentation instrumentation) {
        System.out.println("PatchJNAAgent: premain called");
        instrumentation.addTransformer(new PatchJNAAgent());
    }
}
