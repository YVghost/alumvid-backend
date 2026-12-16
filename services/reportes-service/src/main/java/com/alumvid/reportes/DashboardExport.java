package com.alumvid.reportes;
import java.util.*;
import java.util.zip.*;
import java.nio.charset.StandardCharsets;
import java.io.*;
import java.text.Normalizer;

/** Small dependency-free OOXML and paginated PDF reports. Cells are text, never formulas. */
class DashboardExport {
    private static final Map<String,String> FILTER_LABELS=Map.of("from","Desde","to","Hasta","category","Categoria","q","Producto","supplier","Proveedor","space","Espacio","client","Cliente","driver","Chofer","state","Estado");
    static String value(Object v,String format){
        if(v==null)return "Sin datos";
        if(!(v instanceof Number n))return v.toString();
        String plain=n.doubleValue()==Math.rint(n.doubleValue())?String.valueOf(n.longValue()):String.format(Locale.ROOT,"%.2f",n.doubleValue());
        return switch(format==null?"number":format){case "percent"->plain+" %";case "money"->"$ "+String.format(Locale.ROOT,"%.2f",n.doubleValue());case "minutes"->plain+" min";case "hours"->plain+" h";default->plain;};
    }
    @SuppressWarnings("unchecked")
    static byte[] render(Map<String,Object> data,String section,String format){
        var sections=(Map<String,Object>)data.get("sections");if(!sections.containsKey(section))throw new ApiSupport.Failure(400,"Dashboard desconocido");
        var body=(Map<String,Object>)sections.get(section);
        var lines=new ArrayList<List<String>>();lines.add(List.of("AlumVid - "+body.get("title"),Objects.toString(body.get("description"),"")));
        lines.add(List.of("Generado (UTC)",data.get("generatedAt").toString()));lines.add(List.of("Zona horaria","America/Guayaquil"));
        ((Map<String,Object>)data.get("filters")).entrySet().stream().filter(e->!e.getValue().toString().isBlank()).sorted(Map.Entry.comparingByKey()).forEach(e->lines.add(List.of(FILTER_LABELS.getOrDefault(e.getKey(),e.getKey()),e.getValue().toString())));
        lines.add(List.of());
        lines.add(List.of("Indicador","Valor","Meta","Definicion"));
        for(var m:(List<Map<String,Object>>)body.get("metrics")){
            String fmt=Objects.toString(m.get("format"),"number"),target=m.get("target")==null?"":(("low".equals(m.get("better"))?"<= ":">= ")+value(m.get("target"),fmt));
            lines.add(List.of(m.get("label").toString(),value(m.get("value"),fmt)+(m.get("value")!=null&&"number".equals(fmt)?" "+m.get("unit"):""),target,m.get("definition").toString()));
        }
        var alerts=(List<Map<String,Object>>)body.get("alerts");
        if(alerts!=null){lines.add(List.of());lines.add(List.of("Alertas","Cantidad","Accion sugerida"));for(var a:alerts)lines.add(List.of(a.get("label").toString(),Objects.toString(a.get("count"),"0"),a.get("hint").toString()));}
        for(var panel:(List<Map<String,Object>>)body.get("panels")){
            lines.add(List.of());lines.add(List.of(panel.get("title").toString(),Objects.toString(panel.get("description"),"")));
            var rows=(List<Map<String,Object>>)panel.get("rows");
            if(rows.isEmpty()){lines.add(List.of("Sin datos para el periodo y filtros seleccionados"));continue;}
            var columns=(List<Map<String,Object>>)panel.get("columns");
            if(columns==null)columns=List.of(DashboardService.column("label","Concepto","text"),DashboardService.column("value",Objects.toString(panel.get("unit"),"Valor"),"number"));
            lines.add(columns.stream().map(c->c.get("label").toString()).toList());
            for(var row:rows){var cols=columns;lines.add(cols.stream().map(c->value(row.get(c.get("key").toString()),Objects.toString(c.get("format")))).toList());}
        }
        lines.add(List.of());lines.add(List.of("Como se calculan"));for(var note:(List<String>)body.get("notes"))lines.add(List.of(note));
        try{return format.equals("xlsx")?xlsx(lines):pdf(lines);}catch(IOException e){throw new IllegalStateException("No se pudo generar el reporte",e);}
    }
    private static String xml(String s){return s.replace("&","&amp;").replace("<","&lt;").replace(">","&gt;").replace("\"","&quot;").replaceAll("[\\x00-\\x08\\x0B\\x0C\\x0E-\\x1F]","");}
    static byte[] xlsx(List<List<String>> rows)throws IOException{
        var bytes=new ByteArrayOutputStream();try(var zip=new ZipOutputStream(bytes,StandardCharsets.UTF_8)){
            put(zip,"[Content_Types].xml","<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/><Override PartName=\"/xl/worksheets/sheet1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/></Types>");
            put(zip,"_rels/.rels","<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>");
            put(zip,"xl/workbook.xml","<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><sheets><sheet name=\"AlumVid\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>");
            put(zip,"xl/_rels/workbook.xml.rels","<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>");
            var sheet=new StringBuilder("<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><sheetData>");int n=0;
            for(var row:rows){sheet.append("<row r=\"").append(++n).append("\">");for(String cell:row)sheet.append("<c t=\"inlineStr\"><is><t xml:space=\"preserve\">").append(xml(cell)).append("</t></is></c>");sheet.append("</row>");}sheet.append("</sheetData></worksheet>");put(zip,"xl/worksheets/sheet1.xml",sheet.toString());
        }return bytes.toByteArray();
    }
    private static void put(ZipOutputStream zip,String name,String body)throws IOException{zip.putNextEntry(new ZipEntry(name));zip.write(body.getBytes(StandardCharsets.UTF_8));zip.closeEntry();}
    static byte[] pdf(List<List<String>> rows)throws IOException{
        List<String> lines=new ArrayList<>();for(var row:rows){String line=Normalizer.normalize(String.join(" | ",row),Normalizer.Form.NFD).replaceAll("\\p{M}","").replaceAll("[^\\x20-\\x7E]","?");while(line.length()>105){lines.add(line.substring(0,105));line=line.substring(105);}lines.add(line);}
        int count=Math.max(1,(lines.size()+49)/50);var objects=new ArrayList<String>();objects.add("<< /Type /Catalog /Pages 2 0 R >>");StringBuilder kids=new StringBuilder();for(int i=0;i<count;i++)kids.append(4+2*i).append(" 0 R ");objects.add("<< /Type /Pages /Kids ["+kids+"] /Count "+count+" >>");objects.add("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>");
        for(int i=0;i<count;i++){int stream=5+2*i;objects.add("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 3 0 R >> >> /Contents "+stream+" 0 R >>");StringBuilder content=new StringBuilder("BT /F1 9 Tf 36 756 Td 14 TL\n");for(String line:lines.subList(i*50,Math.min(lines.size(),(i+1)*50)))content.append('(').append(line.replace("\\","\\\\").replace("(","\\(").replace(")","\\)")).append(") Tj T*\n");content.append("ET\n");objects.add("<< /Length "+content.toString().getBytes(StandardCharsets.US_ASCII).length+" >>\nstream\n"+content+"endstream");}
        var out=new ByteArrayOutputStream();out.write("%PDF-1.4\n".getBytes(StandardCharsets.US_ASCII));List<Integer> offsets=new ArrayList<>();offsets.add(0);for(int i=0;i<objects.size();i++){offsets.add(out.size());out.write(((i+1)+" 0 obj\n"+objects.get(i)+"\nendobj\n").getBytes(StandardCharsets.US_ASCII));}int xref=out.size();out.write(("xref\n0 "+(objects.size()+1)+"\n0000000000 65535 f \n").getBytes(StandardCharsets.US_ASCII));for(int offset:offsets.subList(1,offsets.size()))out.write(String.format(Locale.ROOT,"%010d 00000 n \n",offset).getBytes(StandardCharsets.US_ASCII));out.write(("trailer\n<< /Size "+(objects.size()+1)+" /Root 1 0 R >>\nstartxref\n"+xref+"\n%%EOF\n").getBytes(StandardCharsets.US_ASCII));return out.toByteArray();
    }
}
