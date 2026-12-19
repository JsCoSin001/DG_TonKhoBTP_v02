namespace DG_TonKhoBTP_v02.UI.NghiepVuKhac.Kho.TonKho
{
    partial class Frm_DS_LoiKiemKe
    {
        /// <summary>
        /// Required designer variable.
        /// </summary>
        private System.ComponentModel.IContainer components = null;

        /// <summary>
        /// Clean up any resources being used.
        /// </summary>
        /// <param name="disposing">true if managed resources should be disposed; otherwise, false.</param>
        protected override void Dispose(bool disposing)
        {
            if (disposing && (components != null))
            {
                components.Dispose();
            }
            base.Dispose(disposing);
        }

        #region Windows Form Designer generated code

        /// <summary>
        /// Required method for Designer support - do not modify
        /// the contents of this method with the code editor.
        /// </summary>
        private void InitializeComponent()
        {
            this.panel1 = new System.Windows.Forms.Panel();
            this.panel2 = new System.Windows.Forms.Panel();
            this.grvDsLoi_DuyetKiemKe = new System.Windows.Forms.DataGridView();
            this.panel1.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)(this.grvDsLoi_DuyetKiemKe)).BeginInit();
            this.SuspendLayout();
            // 
            // panel1
            // 
            this.panel1.Controls.Add(this.grvDsLoi_DuyetKiemKe);
            this.panel1.Controls.Add(this.panel2);
            this.panel1.Dock = System.Windows.Forms.DockStyle.Fill;
            this.panel1.Location = new System.Drawing.Point(0, 0);
            this.panel1.Name = "panel1";
            this.panel1.Size = new System.Drawing.Size(1059, 569);
            this.panel1.TabIndex = 0;
            // 
            // panel2
            // 
            this.panel2.Dock = System.Windows.Forms.DockStyle.Top;
            this.panel2.Location = new System.Drawing.Point(0, 0);
            this.panel2.Name = "panel2";
            this.panel2.Size = new System.Drawing.Size(1059, 56);
            this.panel2.TabIndex = 0;
            // 
            // grvDsLoi_DuyetKiemKe
            // 
            this.grvDsLoi_DuyetKiemKe.ColumnHeadersHeightSizeMode = System.Windows.Forms.DataGridViewColumnHeadersHeightSizeMode.AutoSize;
            this.grvDsLoi_DuyetKiemKe.Dock = System.Windows.Forms.DockStyle.Fill;
            this.grvDsLoi_DuyetKiemKe.Location = new System.Drawing.Point(0, 56);
            this.grvDsLoi_DuyetKiemKe.Name = "grvDsLoi_DuyetKiemKe";
            this.grvDsLoi_DuyetKiemKe.Size = new System.Drawing.Size(1059, 513);
            this.grvDsLoi_DuyetKiemKe.TabIndex = 1;
            // 
            // Frm_DS_LoiKiemKe
            // 
            this.AutoScaleDimensions = new System.Drawing.SizeF(6F, 13F);
            this.AutoScaleMode = System.Windows.Forms.AutoScaleMode.Font;
            this.ClientSize = new System.Drawing.Size(1059, 569);
            this.Controls.Add(this.panel1);
            this.Name = "Frm_DS_LoiKiemKe";
            this.Text = "Frm_DS_LoiKiemKe";
            this.panel1.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)(this.grvDsLoi_DuyetKiemKe)).EndInit();
            this.ResumeLayout(false);

        }

        #endregion

        private System.Windows.Forms.Panel panel1;
        private System.Windows.Forms.Panel panel2;
        private System.Windows.Forms.DataGridView grvDsLoi_DuyetKiemKe;
    }
}