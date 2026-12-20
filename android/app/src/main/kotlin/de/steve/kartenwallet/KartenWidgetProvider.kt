package de.steve.kartenwallet

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin
import java.io.File

class KartenWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    private fun updateAppWidget(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int
    ) {
        val prefs = HomeWidgetPlugin.getData(context)
        val views = RemoteViews(context.packageName, R.layout.karten_widget)

        val openCount = prefs.getInt("shopping_open_count", 0)
        views.setTextViewText(R.id.widget_btn_shopping, "Einkauf ($openCount)")

        val card1Id = prefs.getInt("widget_card_1_id", -1)
        val card1Name = prefs.getString("widget_card_1_name", "Lidl Plus") ?: "Lidl Plus"
        val card1Sub = prefs.getString("widget_card_1_sub", "Tippen zum Öffnen") ?: "Tippen zum Öffnen"
        val barcodePath = prefs.getString("widget_barcode_path", null)

        views.setTextViewText(R.id.widget_card_1_title, card1Name)
        views.setTextViewText(R.id.widget_card_1_sub, card1Sub)

        val bitmap = barcodePath?.let { path ->
            val file = File(path)
            if (file.exists()) BitmapFactory.decodeFile(file.absolutePath) else null
        }
        if (bitmap != null) {
            views.setImageViewBitmap(R.id.widget_barcode_img, bitmap)
            views.setViewVisibility(R.id.widget_barcode_img, View.VISIBLE)
            views.setViewVisibility(R.id.widget_barcode_fallback, View.GONE)
        } else {
            views.setViewVisibility(R.id.widget_barcode_img, View.GONE)
            views.setViewVisibility(R.id.widget_barcode_fallback, View.VISIBLE)
        }

        val card2Id = prefs.getInt("widget_card_2_id", -1)
        val card2Name = prefs.getString("widget_card_2_name", "Payback") ?: "Payback"
        val card2Sub = prefs.getString("widget_card_2_sub", "EAN13") ?: "EAN13"
        views.setTextViewText(R.id.widget_card_2_title, card2Name)
        views.setTextViewText(R.id.widget_card_2_sub, card2Sub)

        val card3Id = prefs.getInt("widget_card_3_id", -1)
        val card3Name = prefs.getString("widget_card_3_name", "dm") ?: "dm"
        val card3Sub = prefs.getString("widget_card_3_sub", "CODE128") ?: "CODE128"
        views.setTextViewText(R.id.widget_card_3_title, card3Name)
        views.setTextViewText(R.id.widget_card_3_sub, card3Sub)

        views.setOnClickPendingIntent(
            R.id.widget_card_1,
            deepLinkIntent(context, "kartenwallet://card/$card1Id", appWidgetId * 10 + 1)
        )
        views.setOnClickPendingIntent(
            R.id.widget_card_2,
            deepLinkIntent(context, "kartenwallet://card/$card2Id", appWidgetId * 10 + 2)
        )
        views.setOnClickPendingIntent(
            R.id.widget_card_3,
            deepLinkIntent(context, "kartenwallet://card/$card3Id", appWidgetId * 10 + 3)
        )
        views.setOnClickPendingIntent(
            R.id.widget_btn_shopping,
            deepLinkIntent(context, "kartenwallet://shopping", appWidgetId * 10 + 4)
        )
        views.setOnClickPendingIntent(
            R.id.widget_btn_add,
            deepLinkIntent(context, "kartenwallet://add", appWidgetId * 10 + 5)
        )

        appWidgetManager.updateAppWidget(appWidgetId, views)
    }

    private fun deepLinkIntent(context: Context, uriString: String, requestCode: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            data = Uri.parse(uriString)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}