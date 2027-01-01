package org.rimeos.camera.test;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import java.io.File;
import java.io.FileNotFoundException;
import java.io.FileOutputStream;
import java.io.IOException;

/** Darkroom's looks, two of them, for the test of how they get into Camera. Java, as it runs without the app's own libraries. */
public class StandIn extends ContentProvider {
    @Override public boolean onCreate() { return true; }
    @Override public Cursor query(Uri uri, String[] columns, String where, String[] with, String order) {
        MatrixCursor c = new MatrixCursor(new String[] { "id", "pack", "name", "kind" });
        c.addRow(new Object[] { "one/1", "Mine", "Rain", "cube" }); c.addRow(new Object[] { "two", "", "Dusk", "cube" });
        return c;
    }
    @Override public ParcelFileDescriptor openFile(Uri uri, String mode) throws FileNotFoundException {
        String id = uri.getLastPathSegment();
        if (!"one/1".equals(id) && !"two".equals(id)) throw new FileNotFoundException(id);
        StringBuilder s = new StringBuilder("TITLE \"" + id + "\"\nLUT_3D_SIZE 2\n");
        for (int i = 0; i < 8; i++) s.append((i & 1) * 0.5).append(' ').append(i >> 1 & 1).append(' ').append(i >> 2).append('\n');
        File f = new File(getContext().getCacheDir(), "two".equals(id) ? "two.cube" : "one.cube");
        try (FileOutputStream o = new FileOutputStream(f)) { o.write(s.toString().getBytes()); } catch (IOException e) { throw new FileNotFoundException(e.toString()); }
        return ParcelFileDescriptor.open(f, ParcelFileDescriptor.MODE_READ_ONLY);
    }
    @Override public String getType(Uri uri) { return null; }
    @Override public Uri insert(Uri uri, ContentValues v) { return null; }
    @Override public int delete(Uri uri, String where, String[] with) { return 0; }
    @Override public int update(Uri uri, ContentValues v, String where, String[] with) { return 0; }
}
