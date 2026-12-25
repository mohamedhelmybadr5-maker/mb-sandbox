package com.mohamedbadr.guest;

import android.app.Activity;
import android.os.Bundle;
import android.widget.TextView;
import android.graphics.Color;
import android.view.Gravity;

public class GuestActivity extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        TextView tv = new TextView(this);
        tv.setText("أنا تطبيق شغال جوه البيئة المعزولة");
        tv.setTextSize(22f);
        tv.setTextColor(Color.parseColor("#00E5A0"));
        tv.setGravity(Gravity.CENTER);
        setContentView(tv);
    }
}
